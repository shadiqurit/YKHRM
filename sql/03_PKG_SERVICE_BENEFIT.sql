/* ============================================================================
   03_PKG_SERVICE_BENEFIT.sql
   Package HRM.PKG_SERVICE_BENEFIT (Business Logic & Data Processing Only)

   Calculation Rules (Option 1, Option 2 & Notice Pay computed & stored on
   every TEMP/FINAL record):
   - Eligibility: ACTIVE employees (EMP_STATUS = 'A', not in EMP_ENDED) with
     valid JOINING_DATE <= LAST_WORKING_DAY and ABASIC > 0 (or TYPE = 'P').
   - Service Benefit (Option 1 — Page 101 & Option 2 — Page 102):
       * < 3 months           : Not eligible for Service Benefit (amounts = 0;
                                excluded from Page 101 & Page 102 reports)
       * 3 to 11 months       : Option 1 = Treated as 1 year -> 7 days
                                           ROUND(1 * (ABASIC / 30) * 7)
                                Option 2 = 1 Month Basic Salary (ROUND(ABASIC))
       * 1-3 completed years  : Option 1 = 7 days / year
       * 4-9 completed years  : Option 1 = 15 days / year
       * 10+ completed years  : Option 1 = 30 days / year
       * >= 1 completed year  : Option 2 = ROUND(SERVICE_YEARS * ABASIC)
   - Notice Pay (Page 103):
       * EVERY employee (any service length) gets 2 Months Basic Salary:
         NOTICE_PAY_MONTHS   = 2
         NOTICE_TOTAL_SALARY = ROUND(ABASIC * 2)
         NOTICE_STAMP_AMT    = 10 if NOTICE_TOTAL_SALARY > 10, else 0
         NOTICE_NET_PAY      = NOTICE_TOTAL_SALARY - NOTICE_STAMP_AMT
   - Production-Based Override (HRM.PR_DEPARTMENT.TYPE = 'P', linked via
     HRM.PR_EMPLOYEE_LIST.SEC_ID = HRM.PR_DEPARTMENT.DPT_ID):
       * Gross Salary (AGROSS) and Basic Salary (ABASIC) are BOTH overridden
         to 9000 for Option 1, Option 2, and Notice Pay.
   - Stamp: 10 if Total > 10, else 0.

   Note: Page 101 (Option 1), Page 102 (Option 2), and Page 103 (Notice Pay)
         PL/SQL Dynamic Content reports are kept separate in apex/page_101_report.sql,
         apex/page_102_report.sql, and apex/page_103_report.sql for easy manual
         CSS/HTML adjustments.
   ============================================================================ */

CREATE OR REPLACE PACKAGE HRM.PKG_SERVICE_BENEFIT
AS
    c_company_name        CONSTANT VARCHAR2 (100) := 'Y. K. Knitwear Limited';
    c_stamp_amount        CONSTANT NUMBER := 10;
    c_prod_salary         CONSTANT NUMBER := 9000;
    c_notice_pay_months   CONSTANT NUMBER := 2;

    FUNCTION is_production_emp (
        p_emp_id   IN NUMBER)
        RETURN VARCHAR2;

    FUNCTION get_service_months (
        p_joining_date       IN DATE,
        p_last_working_day   IN DATE)
        RETURN NUMBER;

    FUNCTION get_service_years (
        p_joining_date       IN DATE,
        p_last_working_day   IN DATE)
        RETURN NUMBER;

    FUNCTION get_entitled_days (
        p_service_years    IN NUMBER,
        p_service_months   IN NUMBER DEFAULT NULL)
        RETURN NUMBER;

    FUNCTION calc_option1_benefit (
        p_service_years    IN NUMBER,
        p_service_months   IN NUMBER,
        p_abasic           IN NUMBER)
        RETURN NUMBER;

    FUNCTION calc_option2_benefit (
        p_service_years    IN NUMBER,
        p_service_months   IN NUMBER,
        p_abasic           IN NUMBER)
        RETURN NUMBER;

    FUNCTION calc_notice_pay (
        p_abasic          IN NUMBER,
        p_notice_months   IN NUMBER DEFAULT c_notice_pay_months)
        RETURN NUMBER;

    -- Temporary / test calculation (ACTIVE employees only; computes BOTH Option 1 & Option 2):
    --   * If p_calc_date IS NOT NULL : calculates ACTIVE employees using p_calc_date
    --   * If p_calc_date IS NULL     : calculates ACTIVE employees stored in
    --                                  HRM.EMP_SB_EMPLOYEE using their LAST_WORKING_DAY
    PROCEDURE process_temp (
        p_calc_date       IN     DATE DEFAULT NULL,
        p_dpt_id          IN     NUMBER DEFAULT NULL,
        p_ended_status    IN     VARCHAR2 DEFAULT NULL,
        p_emp_id          IN     NUMBER DEFAULT NULL,
        p_user            IN     VARCHAR2 DEFAULT NULL,
        p_processed_cnt      OUT NUMBER,
        p_skipped_cnt        OUT NUMBER);

    -- Final submit process (STRICTLY for ACTIVE employees stored in HRM.EMP_SB_EMPLOYEE;
    -- computes & locks BOTH Option 1 & Option 2)
    PROCEDURE process_final (
        p_from_date       IN     DATE DEFAULT NULL,
        p_to_date         IN     DATE DEFAULT NULL,
        p_dpt_id          IN     NUMBER DEFAULT NULL,
        p_ended_status    IN     VARCHAR2 DEFAULT NULL,
        p_emp_id          IN     NUMBER DEFAULT NULL,
        p_user            IN     VARCHAR2 DEFAULT NULL,
        p_processed_cnt      OUT NUMBER,
        p_skipped_cnt        OUT NUMBER);

    -- Promote a TEMP record to FINAL (only succeeds if employee is ACTIVE
    -- and registered in HRM.EMP_SB_EMPLOYEE; refreshes & locks BOTH Option 1 & Option 2)
    PROCEDURE finalize_temp (
        p_sb_id   IN NUMBER,
        p_user    IN VARCHAR2 DEFAULT NULL);

    -- Mark a FINAL record as PAID
    PROCEDURE mark_paid (
        p_sb_id       IN NUMBER,
        p_paid_date   IN DATE DEFAULT SYSDATE,
        p_remarks     IN VARCHAR2 DEFAULT NULL,
        p_user        IN VARCHAR2 DEFAULT NULL);

    -- Delete a TEMP record (FINAL records cannot be deleted)
    PROCEDURE delete_temp (
        p_sb_id   IN NUMBER);

    -- Clear all TEMP test records (optionally by section or user; never touches FINAL)
    PROCEDURE clear_all_temp (
        p_dpt_id   IN NUMBER DEFAULT NULL,
        p_user     IN VARCHAR2 DEFAULT NULL);
END PKG_SERVICE_BENEFIT;
/

CREATE OR REPLACE PACKAGE BODY HRM.PKG_SERVICE_BENEFIT
AS
    FUNCTION get_current_user (p_user IN VARCHAR2)
        RETURN VARCHAR2
    IS
    BEGIN
        RETURN COALESCE (p_user, SYS_CONTEXT ('APEX$SESSION', 'APP_USER'), USER);
    END get_current_user;

    FUNCTION is_production_emp (
        p_emp_id   IN NUMBER)
        RETURN VARCHAR2
    IS
        v_type   VARCHAR2 (10);
    BEGIN
        SELECT UPPER (TRIM (NVL (prd.TYPE, 'F')))
          INTO v_type
          FROM HRM.PR_EMPLOYEE_LIST pel
               LEFT JOIN HRM.PR_DEPARTMENT prd
                   ON prd.DPT_ID = pel.SEC_ID
         WHERE pel.EMP_ID = p_emp_id;

        RETURN CASE WHEN v_type = 'P' THEN 'Y' ELSE 'N' END;
    EXCEPTION
        WHEN NO_DATA_FOUND
        THEN
            RETURN 'N';
    END is_production_emp;

    FUNCTION get_service_months (
        p_joining_date       IN DATE,
        p_last_working_day   IN DATE)
        RETURN NUMBER
    IS
    BEGIN
        IF p_joining_date IS NULL
           OR p_last_working_day IS NULL
           OR TRUNC (p_last_working_day) < TRUNC (p_joining_date)
        THEN
            RETURN 0;
        END IF;

        RETURN GREATEST (0, FLOOR (MONTHS_BETWEEN (p_last_working_day, p_joining_date)));
    END get_service_months;

    FUNCTION get_service_years (
        p_joining_date       IN DATE,
        p_last_working_day   IN DATE)
        RETURN NUMBER
    IS
    BEGIN
        RETURN FLOOR (get_service_months (p_joining_date, p_last_working_day) / 12);
    END get_service_years;

    FUNCTION get_entitled_days (
        p_service_years    IN NUMBER,
        p_service_months   IN NUMBER DEFAULT NULL)
        RETURN NUMBER
    IS
    BEGIN
        IF NVL (p_service_years, 0) >= 10
        THEN
            RETURN 30;
        ELSIF NVL (p_service_years, 0) BETWEEN 4 AND 9
        THEN
            RETURN 15;
        ELSIF NVL (p_service_years, 0) BETWEEN 1 AND 3
        THEN
            RETURN 7;
        ELSIF NVL (p_service_years, 0) = 0
              AND NVL (p_service_months, 0) BETWEEN 3 AND 11
        THEN
            -- Option 1: 3 to 11 months service is treated as 1 year -> 7 days
            RETURN 7;
        ELSE
            RETURN 0;
        END IF;
    END get_entitled_days;

    FUNCTION calc_option1_benefit (
        p_service_years    IN NUMBER,
        p_service_months   IN NUMBER,
        p_abasic           IN NUMBER)
        RETURN NUMBER
    IS
        v_days   NUMBER;
    BEGIN
        IF NVL (p_abasic, 0) <= 0 OR NVL (p_service_months, 0) < 3
        THEN
            RETURN 0;
        END IF;

        IF NVL (p_service_years, 0) = 0
        THEN
            -- Option 1: 3 to 11 months treated as 1 year -> 7 days
            RETURN ROUND (1 * (p_abasic / 30) * 7);
        END IF;

        v_days := get_entitled_days (p_service_years, p_service_months);
        RETURN ROUND (p_service_years * (p_abasic / 30) * v_days);
    END calc_option1_benefit;

    FUNCTION calc_option2_benefit (
        p_service_years    IN NUMBER,
        p_service_months   IN NUMBER,
        p_abasic           IN NUMBER)
        RETURN NUMBER
    IS
    BEGIN
        IF NVL (p_abasic, 0) <= 0 OR NVL (p_service_months, 0) < 3
        THEN
            RETURN 0;
        END IF;

        IF NVL (p_service_years, 0) = 0
        THEN
            -- 3 to 11 months -> 1 month Basic Salary
            RETURN ROUND (p_abasic);
        END IF;

        -- Option 2: Completed Years * Basic Salary
        RETURN ROUND (p_service_years * p_abasic);
    END calc_option2_benefit;

    FUNCTION calc_notice_pay (
        p_abasic          IN NUMBER,
        p_notice_months   IN NUMBER DEFAULT c_notice_pay_months)
        RETURN NUMBER
    IS
    BEGIN
        IF NVL (p_abasic, 0) <= 0 OR NVL (p_notice_months, 0) <= 0
        THEN
            RETURN 0;
        END IF;

        RETURN ROUND (p_abasic * p_notice_months);
    END calc_notice_pay;

    PROCEDURE process_temp (
        p_calc_date       IN     DATE DEFAULT NULL,
        p_dpt_id          IN     NUMBER DEFAULT NULL,
        p_ended_status    IN     VARCHAR2 DEFAULT NULL,
        p_emp_id          IN     NUMBER DEFAULT NULL,
        p_user            IN     VARCHAR2 DEFAULT NULL,
        p_processed_cnt      OUT NUMBER,
        p_skipped_cnt        OUT NUMBER)
    IS
        v_user             VARCHAR2 (200) := get_current_user (p_user);
        v_calc_date        DATE := TRUNC (p_calc_date);
        v_lwd              DATE;
        v_service_months   NUMBER;
        v_service_years    NUMBER;
        v_entitled_days    NUMBER;
        v_daily_rate       NUMBER;
        v_total_benefit    NUMBER;
        v_stamp_amt        NUMBER;
        v_payable_amt      NUMBER;
        v_opt2_total       NUMBER;
        v_opt2_stamp       NUMBER;
        v_opt2_payable     NUMBER;
        v_notice_months    NUMBER;
        v_notice_total     NUMBER;
        v_notice_stamp     NUMBER;
        v_notice_net       NUMBER;
        v_final_exists     NUMBER;
        v_remarks          VARCHAR2 (500);
    BEGIN
        p_processed_cnt := 0;
        p_skipped_cnt   := 0;

        -- ONLY ACTIVE employees (EMP_STATUS = 'A' and NOT in EMP_ENDED)
        FOR rec IN (
            SELECT sbe.SB_EMP_ID,
                   v.EMP_ID,
                   v.EMP_CODE,
                   v.DPT_ID,
                   v.DSG_ID,
                   v.EMP_F_NAME AS EMP_NAME,
                   v.DESIG_NAME,
                   v.SEC_NAME,
                   sbe.ENDED_STATUS,
                   v.EMP_JOINING_DATE AS JOINING_DATE,
                   sbe.LAST_WORKING_DAY AS QUEUE_LWD,
                   CASE
                       WHEN UPPER (TRIM (NVL (prd.TYPE, 'F'))) = 'P' THEN c_prod_salary
                       ELSE NVL (v.AGROSS, 0)
                   END AS AGROSS,
                   CASE
                       WHEN UPPER (TRIM (NVL (prd.TYPE, 'F'))) = 'P' THEN c_prod_salary
                       ELSE NVL (v.ABASIC, 0)
                   END AS ABASIC,
                   sbe.REMARKS
              FROM HRM.V_EMP_INFO v
                   INNER JOIN HRM.PR_EMPLOYEE_LIST pel
                       ON pel.EMP_ID = v.EMP_ID
                   LEFT JOIN HRM.PR_DEPARTMENT prd
                       ON prd.DPT_ID = pel.SEC_ID
                   LEFT JOIN HRM.EMP_SB_EMPLOYEE sbe
                       ON sbe.EMP_ID = v.EMP_ID
                      AND sbe.STATUS IN ('PENDING', 'CALCULATED')
             WHERE NVL (v.EMP_STATUS, 'I') = 'A'
               AND NOT EXISTS
                       (SELECT 1
                          FROM HRM.EMP_ENDED ed
                         WHERE ed.EMP_ID = v.EMP_ID)
               AND (p_dpt_id IS NULL OR v.DPT_ID = p_dpt_id)
               AND (p_emp_id IS NULL OR v.EMP_ID = p_emp_id)
               AND (
                       -- When p_calc_date is given: test-calculate active employees on that date
                       (v_calc_date IS NOT NULL
                        AND (p_ended_status IS NULL OR sbe.ENDED_STATUS = p_ended_status))
                    OR -- Otherwise (no temp date): ONLY active employees stored in HRM.EMP_SB_EMPLOYEE
                       (v_calc_date IS NULL
                        AND sbe.SB_EMP_ID IS NOT NULL
                        AND (p_ended_status IS NULL OR sbe.ENDED_STATUS = p_ended_status))
                   )
             ORDER BY v.SEC_NAME, v.EMP_CODE
        )
        LOOP
            -- Skip if already finalized
            SELECT COUNT (1)
              INTO v_final_exists
              FROM HRM.EMP_SERVICE_BENEFIT
             WHERE EMP_ID = rec.EMP_ID
               AND RECORD_TYPE = 'FINAL';

            IF v_final_exists > 0
            THEN
                p_skipped_cnt := p_skipped_cnt + 1;
                CONTINUE;
            END IF;

            IF v_calc_date IS NOT NULL
            THEN
                v_lwd     := v_calc_date;
                v_remarks := NVL (rec.REMARKS, 'Temporary calculation (active employee test)');
            ELSE
                v_lwd     := rec.QUEUE_LWD;
                v_remarks := NVL (rec.REMARKS, 'Temporary calculation (service benefit queue)');
            END IF;

            IF rec.JOINING_DATE IS NULL
               OR v_lwd IS NULL
               OR TRUNC (v_lwd) < TRUNC (rec.JOINING_DATE)
               OR rec.ABASIC <= 0
            THEN
                p_skipped_cnt := p_skipped_cnt + 1;
                CONTINUE;
            END IF;

            v_service_months := get_service_months (rec.JOINING_DATE, v_lwd);
            v_service_years  := FLOOR (v_service_months / 12);
            v_entitled_days  := get_entitled_days (v_service_years, v_service_months);

            -- Option 1 (Page 101; 0 when < 3 months)
            v_daily_rate    := ROUND (rec.ABASIC / 30, 2);
            v_total_benefit := calc_option1_benefit (v_service_years, v_service_months, rec.ABASIC);
            v_stamp_amt     := CASE WHEN v_total_benefit > c_stamp_amount THEN c_stamp_amount ELSE 0 END;
            v_payable_amt   := v_total_benefit - v_stamp_amt;

            -- Option 2 (Page 102; 0 when < 3 months)
            v_opt2_total    := calc_option2_benefit (v_service_years, v_service_months, rec.ABASIC);
            v_opt2_stamp    := CASE WHEN v_opt2_total > c_stamp_amount THEN c_stamp_amount ELSE 0 END;
            v_opt2_payable  := v_opt2_total - v_opt2_stamp;

            -- Notice Pay (Page 103; EVERY employee gets 2 months basic)
            v_notice_months := c_notice_pay_months;
            v_notice_total  := calc_notice_pay (rec.ABASIC, v_notice_months);
            v_notice_stamp  := CASE WHEN v_notice_total > c_stamp_amount THEN c_stamp_amount ELSE 0 END;
            v_notice_net    := v_notice_total - v_notice_stamp;

            -- Replace any existing TEMP test calculation for this employee
            DELETE FROM HRM.EMP_SERVICE_BENEFIT
             WHERE EMP_ID = rec.EMP_ID
               AND RECORD_TYPE = 'TEMP';

            INSERT INTO HRM.EMP_SERVICE_BENEFIT (
                SB_EMP_ID,
                EMP_ID,
                EMP_CODE,
                DPT_ID,
                DSG_ID,
                EMP_NAME,
                DESIG_NAME,
                SEC_NAME,
                ENDED_STATUS,
                JOINING_DATE,
                LAST_WORKING_DAY,
                SERVICE_MONTHS,
                SERVICE_YEARS,
                AGROSS,
                ABASIC,
                DAILY_WAGES_RATE,
                ENTITLED_DAYS,
                TOTAL_BENEFIT,
                STAMP_AMT,
                PAYABLE_AMT,
                OPT2_TOTAL_BENEFIT,
                OPT2_STAMP_AMT,
                OPT2_PAYABLE_AMT,
                NOTICE_PAY_MONTHS,
                NOTICE_TOTAL_SALARY,
                NOTICE_STAMP_AMT,
                NOTICE_NET_PAY,
                RECORD_TYPE,
                BENEFIT_STATUS,
                PROCESS_DATE,
                PROCESSED_BY,
                REMARKS)
            VALUES (
                rec.SB_EMP_ID,
                rec.EMP_ID,
                rec.EMP_CODE,
                rec.DPT_ID,
                rec.DSG_ID,
                rec.EMP_NAME,
                rec.DESIG_NAME,
                rec.SEC_NAME,
                rec.ENDED_STATUS,
                rec.JOINING_DATE,
                v_lwd,
                v_service_months,
                v_service_years,
                rec.AGROSS,
                rec.ABASIC,
                v_daily_rate,
                v_entitled_days,
                v_total_benefit,
                v_stamp_amt,
                v_payable_amt,
                v_opt2_total,
                v_opt2_stamp,
                v_opt2_payable,
                v_notice_months,
                v_notice_total,
                v_notice_stamp,
                v_notice_net,
                'TEMP',
                'TEMP',
                SYSDATE,
                v_user,
                v_remarks);

            p_processed_cnt := p_processed_cnt + 1;
        END LOOP;
    END process_temp;

    PROCEDURE process_final (
        p_from_date       IN     DATE DEFAULT NULL,
        p_to_date         IN     DATE DEFAULT NULL,
        p_dpt_id          IN     NUMBER DEFAULT NULL,
        p_ended_status    IN     VARCHAR2 DEFAULT NULL,
        p_emp_id          IN     NUMBER DEFAULT NULL,
        p_user            IN     VARCHAR2 DEFAULT NULL,
        p_processed_cnt      OUT NUMBER,
        p_skipped_cnt        OUT NUMBER)
    IS
        v_user             VARCHAR2 (200) := get_current_user (p_user);
        v_service_months   NUMBER;
        v_service_years    NUMBER;
        v_entitled_days    NUMBER;
        v_daily_rate       NUMBER;
        v_total_benefit    NUMBER;
        v_stamp_amt        NUMBER;
        v_payable_amt      NUMBER;
        v_opt2_total       NUMBER;
        v_opt2_stamp       NUMBER;
        v_opt2_payable     NUMBER;
        v_notice_months    NUMBER;
        v_notice_total     NUMBER;
        v_notice_stamp     NUMBER;
        v_notice_net       NUMBER;
        v_final_exists     NUMBER;
    BEGIN
        p_processed_cnt := 0;
        p_skipped_cnt   := 0;

        -- ONLY ACTIVE employees registered in HRM.EMP_SB_EMPLOYEE
        FOR rec IN (
            SELECT sbe.SB_EMP_ID,
                   v.EMP_ID,
                   v.EMP_CODE,
                   v.DPT_ID,
                   v.DSG_ID,
                   v.EMP_F_NAME AS EMP_NAME,
                   v.DESIG_NAME,
                   v.SEC_NAME,
                   sbe.ENDED_STATUS,
                   v.EMP_JOINING_DATE AS JOINING_DATE,
                   sbe.LAST_WORKING_DAY,
                   CASE
                       WHEN UPPER (TRIM (NVL (prd.TYPE, 'F'))) = 'P' THEN c_prod_salary
                       ELSE NVL (v.AGROSS, 0)
                   END AS AGROSS,
                   CASE
                       WHEN UPPER (TRIM (NVL (prd.TYPE, 'F'))) = 'P' THEN c_prod_salary
                       ELSE NVL (v.ABASIC, 0)
                   END AS ABASIC,
                   sbe.REMARKS
              FROM HRM.EMP_SB_EMPLOYEE sbe
                   INNER JOIN HRM.V_EMP_INFO v
                       ON v.EMP_ID = sbe.EMP_ID
                   INNER JOIN HRM.PR_EMPLOYEE_LIST pel
                       ON pel.EMP_ID = v.EMP_ID
                   LEFT JOIN HRM.PR_DEPARTMENT prd
                       ON prd.DPT_ID = pel.SEC_ID
             WHERE sbe.STATUS IN ('PENDING', 'CALCULATED')
               AND NVL (v.EMP_STATUS, 'I') = 'A'
               AND NOT EXISTS
                       (SELECT 1
                          FROM HRM.EMP_ENDED ed
                         WHERE ed.EMP_ID = v.EMP_ID)
               AND (p_from_date IS NULL OR TRUNC (sbe.LAST_WORKING_DAY) >= TRUNC (p_from_date))
               AND (p_to_date IS NULL OR TRUNC (sbe.LAST_WORKING_DAY) <= TRUNC (p_to_date))
               AND (p_dpt_id IS NULL OR v.DPT_ID = p_dpt_id)
               AND (p_ended_status IS NULL OR sbe.ENDED_STATUS = p_ended_status)
               AND (p_emp_id IS NULL OR v.EMP_ID = p_emp_id)
             ORDER BY sbe.LAST_WORKING_DAY, v.SEC_NAME, v.EMP_CODE
        )
        LOOP
            SELECT COUNT (1)
              INTO v_final_exists
              FROM HRM.EMP_SERVICE_BENEFIT
             WHERE EMP_ID = rec.EMP_ID
               AND RECORD_TYPE = 'FINAL';

            IF v_final_exists > 0
            THEN
                p_skipped_cnt := p_skipped_cnt + 1;
                CONTINUE;
            END IF;

            IF rec.JOINING_DATE IS NULL
               OR rec.LAST_WORKING_DAY IS NULL
               OR TRUNC (rec.LAST_WORKING_DAY) < TRUNC (rec.JOINING_DATE)
               OR rec.ABASIC <= 0
            THEN
                p_skipped_cnt := p_skipped_cnt + 1;
                CONTINUE;
            END IF;

            v_service_months := get_service_months (rec.JOINING_DATE, rec.LAST_WORKING_DAY);
            v_service_years  := FLOOR (v_service_months / 12);
            v_entitled_days  := get_entitled_days (v_service_years, v_service_months);

            -- Option 1 (Page 101; 0 when < 3 months)
            v_daily_rate    := ROUND (rec.ABASIC / 30, 2);
            v_total_benefit := calc_option1_benefit (v_service_years, v_service_months, rec.ABASIC);
            v_stamp_amt     := CASE WHEN v_total_benefit > c_stamp_amount THEN c_stamp_amount ELSE 0 END;
            v_payable_amt   := v_total_benefit - v_stamp_amt;

            -- Option 2 (Page 102; 0 when < 3 months)
            v_opt2_total    := calc_option2_benefit (v_service_years, v_service_months, rec.ABASIC);
            v_opt2_stamp    := CASE WHEN v_opt2_total > c_stamp_amount THEN c_stamp_amount ELSE 0 END;
            v_opt2_payable  := v_opt2_total - v_opt2_stamp;

            -- Notice Pay (Page 103; EVERY employee gets 2 months basic)
            v_notice_months := c_notice_pay_months;
            v_notice_total  := calc_notice_pay (rec.ABASIC, v_notice_months);
            v_notice_stamp  := CASE WHEN v_notice_total > c_stamp_amount THEN c_stamp_amount ELSE 0 END;
            v_notice_net    := v_notice_total - v_notice_stamp;

            -- Clean up any previous TEMP test row for this employee before Final Submit
            DELETE FROM HRM.EMP_SERVICE_BENEFIT
             WHERE EMP_ID = rec.EMP_ID
               AND RECORD_TYPE = 'TEMP';

            INSERT INTO HRM.EMP_SERVICE_BENEFIT (
                SB_EMP_ID,
                EMP_ID,
                EMP_CODE,
                DPT_ID,
                DSG_ID,
                EMP_NAME,
                DESIG_NAME,
                SEC_NAME,
                ENDED_STATUS,
                JOINING_DATE,
                LAST_WORKING_DAY,
                SERVICE_MONTHS,
                SERVICE_YEARS,
                AGROSS,
                ABASIC,
                DAILY_WAGES_RATE,
                ENTITLED_DAYS,
                TOTAL_BENEFIT,
                STAMP_AMT,
                PAYABLE_AMT,
                OPT2_TOTAL_BENEFIT,
                OPT2_STAMP_AMT,
                OPT2_PAYABLE_AMT,
                NOTICE_PAY_MONTHS,
                NOTICE_TOTAL_SALARY,
                NOTICE_STAMP_AMT,
                NOTICE_NET_PAY,
                RECORD_TYPE,
                BENEFIT_STATUS,
                PROCESS_DATE,
                PROCESSED_BY,
                FINALIZED_DATE,
                FINALIZED_BY,
                REMARKS)
            VALUES (
                rec.SB_EMP_ID,
                rec.EMP_ID,
                rec.EMP_CODE,
                rec.DPT_ID,
                rec.DSG_ID,
                rec.EMP_NAME,
                rec.DESIG_NAME,
                rec.SEC_NAME,
                rec.ENDED_STATUS,
                rec.JOINING_DATE,
                rec.LAST_WORKING_DAY,
                v_service_months,
                v_service_years,
                rec.AGROSS,
                rec.ABASIC,
                v_daily_rate,
                v_entitled_days,
                v_total_benefit,
                v_stamp_amt,
                v_payable_amt,
                v_opt2_total,
                v_opt2_stamp,
                v_opt2_payable,
                v_notice_months,
                v_notice_total,
                v_notice_stamp,
                v_notice_net,
                'FINAL',
                'FINAL',
                SYSDATE,
                v_user,
                SYSDATE,
                v_user,
                rec.REMARKS);

            -- Mark queue entry as CALCULATED (employee will be ended/inactivated manually later)
            UPDATE HRM.EMP_SB_EMPLOYEE
               SET STATUS = 'CALCULATED'
             WHERE SB_EMP_ID = rec.SB_EMP_ID
               AND STATUS = 'PENDING';

            p_processed_cnt := p_processed_cnt + 1;
        END LOOP;
    END process_final;

    PROCEDURE finalize_temp (
        p_sb_id   IN NUMBER,
        p_user    IN VARCHAR2 DEFAULT NULL)
    IS
        v_user             VARCHAR2 (200) := get_current_user (p_user);
        v_emp_id           NUMBER;
        v_rec_type         VARCHAR2 (10);
        v_found_active     BOOLEAN := FALSE;
        v_service_months   NUMBER;
        v_service_years    NUMBER;
        v_entitled_days    NUMBER;
        v_daily_rate       NUMBER;
        v_total_benefit    NUMBER;
        v_stamp_amt        NUMBER;
        v_payable_amt      NUMBER;
        v_opt2_total       NUMBER;
        v_opt2_stamp       NUMBER;
        v_opt2_payable     NUMBER;
        v_notice_months    NUMBER;
        v_notice_total     NUMBER;
        v_notice_stamp     NUMBER;
        v_notice_net       NUMBER;
    BEGIN
        SELECT EMP_ID, RECORD_TYPE
          INTO v_emp_id, v_rec_type
          FROM HRM.EMP_SERVICE_BENEFIT
         WHERE SB_ID = p_sb_id
           FOR UPDATE;

        IF v_rec_type = 'FINAL'
        THEN
            RAISE_APPLICATION_ERROR (-20003, 'Record is already final submitted.');
        END IF;

        -- Verify employee is ACTIVE and registered in HRM.EMP_SB_EMPLOYEE
        FOR rec IN (
            SELECT sbe.SB_EMP_ID,
                   v.EMP_CODE,
                   v.DPT_ID,
                   v.DSG_ID,
                   v.EMP_F_NAME AS EMP_NAME,
                   v.DESIG_NAME,
                   v.SEC_NAME,
                   sbe.ENDED_STATUS,
                   v.EMP_JOINING_DATE AS JOINING_DATE,
                   sbe.LAST_WORKING_DAY,
                   CASE
                       WHEN UPPER (TRIM (NVL (prd.TYPE, 'F'))) = 'P' THEN c_prod_salary
                       ELSE NVL (v.AGROSS, 0)
                   END AS AGROSS,
                   CASE
                       WHEN UPPER (TRIM (NVL (prd.TYPE, 'F'))) = 'P' THEN c_prod_salary
                       ELSE NVL (v.ABASIC, 0)
                   END AS ABASIC,
                   sbe.REMARKS
              FROM HRM.EMP_SB_EMPLOYEE sbe
                   INNER JOIN HRM.V_EMP_INFO v
                       ON v.EMP_ID = sbe.EMP_ID
                   INNER JOIN HRM.PR_EMPLOYEE_LIST pel
                       ON pel.EMP_ID = v.EMP_ID
                   LEFT JOIN HRM.PR_DEPARTMENT prd
                       ON prd.DPT_ID = pel.SEC_ID
             WHERE v.EMP_ID = v_emp_id
               AND sbe.STATUS IN ('PENDING', 'CALCULATED')
               AND NVL (v.EMP_STATUS, 'I') = 'A'
               AND NOT EXISTS
                       (SELECT 1
                          FROM HRM.EMP_ENDED ed
                         WHERE ed.EMP_ID = v.EMP_ID)
        )
        LOOP
            v_found_active   := TRUE;

            IF rec.JOINING_DATE IS NULL
               OR rec.LAST_WORKING_DAY IS NULL
               OR TRUNC (rec.LAST_WORKING_DAY) < TRUNC (rec.JOINING_DATE)
               OR rec.ABASIC <= 0
            THEN
                RAISE_APPLICATION_ERROR (
                    -20002,
                    'Employee is not eligible for Final Submit (invalid Joining Date / LWD or ABASIC <= 0).');
            END IF;

            v_service_months := get_service_months (rec.JOINING_DATE, rec.LAST_WORKING_DAY);
            v_service_years  := FLOOR (v_service_months / 12);
            v_entitled_days  := get_entitled_days (v_service_years, v_service_months);

            -- Option 1 (Page 101; 0 when < 3 months)
            v_daily_rate    := ROUND (rec.ABASIC / 30, 2);
            v_total_benefit := calc_option1_benefit (v_service_years, v_service_months, rec.ABASIC);
            v_stamp_amt     := CASE WHEN v_total_benefit > c_stamp_amount THEN c_stamp_amount ELSE 0 END;
            v_payable_amt   := v_total_benefit - v_stamp_amt;

            -- Option 2 (Page 102; 0 when < 3 months)
            v_opt2_total    := calc_option2_benefit (v_service_years, v_service_months, rec.ABASIC);
            v_opt2_stamp    := CASE WHEN v_opt2_total > c_stamp_amount THEN c_stamp_amount ELSE 0 END;
            v_opt2_payable  := v_opt2_total - v_opt2_stamp;

            -- Notice Pay (Page 103; EVERY employee gets 2 months basic)
            v_notice_months := c_notice_pay_months;
            v_notice_total  := calc_notice_pay (rec.ABASIC, v_notice_months);
            v_notice_stamp  := CASE WHEN v_notice_total > c_stamp_amount THEN c_stamp_amount ELSE 0 END;
            v_notice_net    := v_notice_total - v_notice_stamp;

            UPDATE HRM.EMP_SERVICE_BENEFIT
               SET SB_EMP_ID           = rec.SB_EMP_ID,
                   EMP_CODE            = rec.EMP_CODE,
                   DPT_ID              = rec.DPT_ID,
                   DSG_ID              = rec.DSG_ID,
                   EMP_NAME            = rec.EMP_NAME,
                   DESIG_NAME          = rec.DESIG_NAME,
                   SEC_NAME            = rec.SEC_NAME,
                   ENDED_STATUS        = rec.ENDED_STATUS,
                   JOINING_DATE        = rec.JOINING_DATE,
                   LAST_WORKING_DAY    = rec.LAST_WORKING_DAY,
                   SERVICE_MONTHS      = v_service_months,
                   SERVICE_YEARS       = v_service_years,
                   AGROSS              = rec.AGROSS,
                   ABASIC              = rec.ABASIC,
                   DAILY_WAGES_RATE    = v_daily_rate,
                   ENTITLED_DAYS       = v_entitled_days,
                   TOTAL_BENEFIT       = v_total_benefit,
                   STAMP_AMT           = v_stamp_amt,
                   PAYABLE_AMT         = v_payable_amt,
                   OPT2_TOTAL_BENEFIT  = v_opt2_total,
                   OPT2_STAMP_AMT      = v_opt2_stamp,
                   OPT2_PAYABLE_AMT    = v_opt2_payable,
                   NOTICE_PAY_MONTHS   = v_notice_months,
                   NOTICE_TOTAL_SALARY = v_notice_total,
                   NOTICE_STAMP_AMT    = v_notice_stamp,
                   NOTICE_NET_PAY      = v_notice_net,
                   RECORD_TYPE         = 'FINAL',
                   BENEFIT_STATUS      = 'FINAL',
                   FINALIZED_DATE      = SYSDATE,
                   FINALIZED_BY        = v_user,
                   REMARKS             = rec.REMARKS
             WHERE SB_ID = p_sb_id;

            UPDATE HRM.EMP_SB_EMPLOYEE
               SET STATUS = 'CALCULATED'
             WHERE SB_EMP_ID = rec.SB_EMP_ID
               AND STATUS = 'PENDING';
        END LOOP;

        IF NOT v_found_active
        THEN
            RAISE_APPLICATION_ERROR (
                -20006,
                'Cannot Final Submit: employee must be ACTIVE (EMP_STATUS = ''A'') and registered in HRM.EMP_SB_EMPLOYEE.');
        END IF;
    END finalize_temp;

    PROCEDURE mark_paid (
        p_sb_id       IN NUMBER,
        p_paid_date   IN DATE DEFAULT SYSDATE,
        p_remarks     IN VARCHAR2 DEFAULT NULL,
        p_user        IN VARCHAR2 DEFAULT NULL)
    IS
        v_user       VARCHAR2 (200) := get_current_user (p_user);
        v_rec_type   VARCHAR2 (10);
        v_status     VARCHAR2 (20);
    BEGIN
        SELECT RECORD_TYPE, BENEFIT_STATUS
          INTO v_rec_type, v_status
          FROM HRM.EMP_SERVICE_BENEFIT
         WHERE SB_ID = p_sb_id
           FOR UPDATE;

        IF v_rec_type != 'FINAL'
        THEN
            RAISE_APPLICATION_ERROR (
                -20007,
                'Temporary records cannot be marked as PAID. Final Submit first.');
        END IF;

        IF v_status = 'PAID'
        THEN
            RAISE_APPLICATION_ERROR (-20004, 'Record is already marked as PAID.');
        END IF;

        UPDATE HRM.EMP_SERVICE_BENEFIT
           SET BENEFIT_STATUS = 'PAID',
               PAID_DATE      = NVL (p_paid_date, SYSDATE),
               PAID_BY        = v_user,
               REMARKS        = NVL (p_remarks, REMARKS)
         WHERE SB_ID = p_sb_id;
    END mark_paid;

    PROCEDURE delete_temp (
        p_sb_id   IN NUMBER)
    IS
        v_rec_type   VARCHAR2 (10);
    BEGIN
        SELECT RECORD_TYPE
          INTO v_rec_type
          FROM HRM.EMP_SERVICE_BENEFIT
         WHERE SB_ID = p_sb_id
           FOR UPDATE;

        IF v_rec_type = 'FINAL'
        THEN
            RAISE_APPLICATION_ERROR (
                -20010,
                'Final submitted service benefit records cannot be deleted.');
        END IF;

        DELETE FROM HRM.EMP_SERVICE_BENEFIT
         WHERE SB_ID = p_sb_id;
    END delete_temp;

    PROCEDURE clear_all_temp (
        p_dpt_id   IN NUMBER DEFAULT NULL,
        p_user     IN VARCHAR2 DEFAULT NULL)
    IS
    BEGIN
        DELETE FROM HRM.EMP_SERVICE_BENEFIT
         WHERE RECORD_TYPE = 'TEMP'
           AND (p_dpt_id IS NULL OR DPT_ID = p_dpt_id)
           AND (p_user IS NULL OR PROCESSED_BY = p_user);
    END clear_all_temp;
END PKG_SERVICE_BENEFIT;
/
