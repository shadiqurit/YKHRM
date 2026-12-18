/* ============================================================================
   03_PKG_SERVICE_BENEFIT.sql
   Package HRM.PKG_SERVICE_BENEFIT
   - Eligibility & slab calculation helpers (using AGROSS / ABASIC)
   - Temporary test calculation (allowed even for active / non-ended employees)
   - Final submit (ONLY for ended / terminated employees in HRM.EMP_ENDED;
     locked against delete & modification once finalized)
   - Date-wise Oracle APEX PL/SQL Dynamic Content report renderer (htp.p)
   ============================================================================ */

CREATE OR REPLACE PACKAGE HRM.PKG_SERVICE_BENEFIT
AS
    c_company_name   CONSTANT VARCHAR2 (100) := 'Y. K. Knitwear Limited';
    c_stamp_amount   CONSTANT NUMBER := 10;

    FUNCTION get_service_years (
        p_joining_date       IN DATE,
        p_last_working_day   IN DATE)
        RETURN NUMBER;

    FUNCTION get_entitled_days (
        p_service_years   IN NUMBER)
        RETURN NUMBER;

    -- Temporary / test calculation:
    --   * If p_calc_date IS NOT NULL : calculates ONLY ACTIVE employees (not in EMP_ENDED)
    --   * If p_calc_date IS NULL     : calculates ONLY INACTIVE / ENDED employees (in EMP_ENDED)
    PROCEDURE process_temp (
        p_calc_date       IN     DATE DEFAULT NULL,
        p_dpt_id          IN     NUMBER DEFAULT NULL,
        p_ended_status    IN     VARCHAR2 DEFAULT NULL,
        p_emp_id          IN     NUMBER DEFAULT NULL,
        p_user            IN     VARCHAR2 DEFAULT NULL,
        p_processed_cnt      OUT NUMBER,
        p_skipped_cnt        OUT NUMBER);

    -- Final submit process (STRICTLY for ended / terminated employees in EMP_ENDED)
    PROCEDURE process_final (
        p_from_date       IN     DATE DEFAULT NULL,
        p_to_date         IN     DATE DEFAULT NULL,
        p_dpt_id          IN     NUMBER DEFAULT NULL,
        p_ended_status    IN     VARCHAR2 DEFAULT NULL,
        p_emp_id          IN     NUMBER DEFAULT NULL,
        p_user            IN     VARCHAR2 DEFAULT NULL,
        p_processed_cnt      OUT NUMBER,
        p_skipped_cnt        OUT NUMBER);

    -- Promote a TEMP record to FINAL (only succeeds if employee is in EMP_ENDED)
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

    -- Date-wise PL/SQL Dynamic Content report (p_record_type: 'FINAL', 'TEMP', or 'ELIGIBLE')
    PROCEDURE render_report (
        p_from_date      IN DATE DEFAULT NULL,
        p_to_date        IN DATE DEFAULT NULL,
        p_dpt_id         IN NUMBER DEFAULT NULL,
        p_ended_status   IN VARCHAR2 DEFAULT NULL,
        p_emp_id         IN NUMBER DEFAULT NULL,
        p_record_type    IN VARCHAR2 DEFAULT 'FINAL');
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

    FUNCTION get_service_years (
        p_joining_date       IN DATE,
        p_last_working_day   IN DATE)
        RETURN NUMBER
    IS
    BEGIN
        IF p_joining_date IS NULL
           OR p_last_working_day IS NULL
           OR p_last_working_day < p_joining_date
        THEN
            RETURN 0;
        END IF;

        RETURN FLOOR (MONTHS_BETWEEN (p_last_working_day, p_joining_date) / 12);
    END get_service_years;

    FUNCTION get_entitled_days (
        p_service_years   IN NUMBER)
        RETURN NUMBER
    IS
    BEGIN
        IF p_service_years IS NULL OR p_service_years < 1
        THEN
            RETURN 0;
        ELSIF p_service_years BETWEEN 1 AND 3
        THEN
            RETURN 7;
        ELSIF p_service_years BETWEEN 4 AND 9
        THEN
            RETURN 15;
        ELSE
            RETURN 30;
        END IF;
    END get_entitled_days;

    PROCEDURE process_temp (
        p_calc_date       IN     DATE DEFAULT NULL,
        p_dpt_id          IN     NUMBER DEFAULT NULL,
        p_ended_status    IN     VARCHAR2 DEFAULT NULL,
        p_emp_id          IN     NUMBER DEFAULT NULL,
        p_user            IN     VARCHAR2 DEFAULT NULL,
        p_processed_cnt      OUT NUMBER,
        p_skipped_cnt        OUT NUMBER)
    IS
        v_user            VARCHAR2 (200) := get_current_user (p_user);
        v_calc_date       DATE := TRUNC (p_calc_date);
        v_lwd             DATE;
        v_service_years   NUMBER;
        v_entitled_days   NUMBER;
        v_daily_rate      NUMBER;
        v_total_benefit   NUMBER;
        v_stamp_amt       NUMBER;
        v_payable_amt     NUMBER;
        v_final_exists    NUMBER;
        v_remarks         VARCHAR2 (500);
    BEGIN
        p_processed_cnt := 0;
        p_skipped_cnt   := 0;

        FOR rec IN (
            SELECT v.EMP_ID,
                   v.EMP_CODE,
                   ed.END_NO,
                   v.DPT_ID,
                   v.DSG_ID,
                   v.EMP_F_NAME AS EMP_NAME,
                   v.DESIG_NAME,
                   v.SEC_NAME,
                   ed.ENDED_STATUS,
                   v.EMP_JOINING_DATE AS JOINING_DATE,
                   ed.ENDED_DATE,
                   NVL (v.AGROSS, 0) AS AGROSS,
                   NVL (v.ABASIC, 0) AS ABASIC,
                   ed.REMARKS
              FROM HRM.V_EMP_INFO v
                   LEFT JOIN HRM.EMP_ENDED ed
                       ON ed.EMP_ID = v.EMP_ID
             WHERE (p_dpt_id IS NULL OR v.DPT_ID = p_dpt_id)
               AND (p_emp_id IS NULL OR v.EMP_ID = p_emp_id)
               AND (
                       -- When P100_TEMP_DATE is given: ONLY ACTIVE employees (not in EMP_ENDED)
                       (v_calc_date IS NOT NULL AND ed.EMP_ID IS NULL)
                    OR -- Otherwise (no temp date): ONLY INACTIVE / ENDED employees (in EMP_ENDED)
                       (v_calc_date IS NULL
                        AND ed.EMP_ID IS NOT NULL
                        AND (p_ended_status IS NULL OR ed.ENDED_STATUS = p_ended_status))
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
                v_remarks := 'Temporary calculation (active employee test)';
            ELSE
                v_lwd     := rec.ENDED_DATE;
                v_remarks := NVL (rec.REMARKS, 'Temporary calculation (ended/inactive employee)');
            END IF;

            v_service_years := get_service_years (rec.JOINING_DATE, v_lwd);
            v_entitled_days := get_entitled_days (v_service_years);

            IF v_service_years < 1 OR v_entitled_days = 0 OR rec.ABASIC <= 0
            THEN
                p_skipped_cnt := p_skipped_cnt + 1;
                CONTINUE;
            END IF;

            v_daily_rate    := ROUND (rec.ABASIC / 30, 2);
            v_total_benefit := ROUND (v_service_years * (rec.ABASIC / 30) * v_entitled_days);
            v_stamp_amt     := CASE WHEN v_total_benefit > c_stamp_amount THEN c_stamp_amount ELSE 0 END;
            v_payable_amt   := v_total_benefit - v_stamp_amt;

            -- Replace any existing TEMP test calculation for this employee
            DELETE FROM HRM.EMP_SERVICE_BENEFIT
             WHERE EMP_ID = rec.EMP_ID
               AND RECORD_TYPE = 'TEMP';

            INSERT INTO HRM.EMP_SERVICE_BENEFIT (
                EMP_ID,
                EMP_CODE,
                END_NO,
                DPT_ID,
                DSG_ID,
                EMP_NAME,
                DESIG_NAME,
                SEC_NAME,
                ENDED_STATUS,
                JOINING_DATE,
                LAST_WORKING_DAY,
                SERVICE_YEARS,
                AGROSS,
                ABASIC,
                DAILY_WAGES_RATE,
                ENTITLED_DAYS,
                TOTAL_BENEFIT,
                STAMP_AMT,
                PAYABLE_AMT,
                RECORD_TYPE,
                BENEFIT_STATUS,
                PROCESS_DATE,
                PROCESSED_BY,
                REMARKS)
            VALUES (
                rec.EMP_ID,
                rec.EMP_CODE,
                rec.END_NO,
                rec.DPT_ID,
                rec.DSG_ID,
                rec.EMP_NAME,
                rec.DESIG_NAME,
                rec.SEC_NAME,
                rec.ENDED_STATUS,
                rec.JOINING_DATE,
                v_lwd,
                v_service_years,
                rec.AGROSS,
                rec.ABASIC,
                v_daily_rate,
                v_entitled_days,
                v_total_benefit,
                v_stamp_amt,
                v_payable_amt,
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
        v_user            VARCHAR2 (200) := get_current_user (p_user);
        v_service_years   NUMBER;
        v_entitled_days   NUMBER;
        v_daily_rate      NUMBER;
        v_total_benefit   NUMBER;
        v_stamp_amt       NUMBER;
        v_payable_amt     NUMBER;
        v_final_exists    NUMBER;
    BEGIN
        p_processed_cnt := 0;
        p_skipped_cnt   := 0;

        -- ONLY employees present in HRM.EMP_ENDED (job ended / terminated)
        FOR rec IN (
            SELECT ed.END_NO,
                   v.EMP_ID,
                   v.EMP_CODE,
                   v.DPT_ID,
                   v.DSG_ID,
                   v.EMP_F_NAME AS EMP_NAME,
                   v.DESIG_NAME,
                   v.SEC_NAME,
                   ed.ENDED_STATUS,
                   v.EMP_JOINING_DATE AS JOINING_DATE,
                   ed.ENDED_DATE AS LAST_WORKING_DAY,
                   NVL (v.AGROSS, 0) AS AGROSS,
                   NVL (v.ABASIC, 0) AS ABASIC,
                   ed.REMARKS
              FROM HRM.EMP_ENDED ed
                   INNER JOIN HRM.V_EMP_INFO v
                       ON v.EMP_ID = ed.EMP_ID
             WHERE (p_from_date IS NULL OR TRUNC (ed.ENDED_DATE) >= TRUNC (p_from_date))
               AND (p_to_date IS NULL OR TRUNC (ed.ENDED_DATE) <= TRUNC (p_to_date))
               AND (p_dpt_id IS NULL OR v.DPT_ID = p_dpt_id)
               AND (p_ended_status IS NULL OR ed.ENDED_STATUS = p_ended_status)
               AND (p_emp_id IS NULL OR v.EMP_ID = p_emp_id)
             ORDER BY ed.ENDED_DATE, v.SEC_NAME, v.EMP_CODE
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

            v_service_years := get_service_years (rec.JOINING_DATE, rec.LAST_WORKING_DAY);
            v_entitled_days := get_entitled_days (v_service_years);

            IF v_service_years < 1 OR v_entitled_days = 0 OR rec.ABASIC <= 0
            THEN
                p_skipped_cnt := p_skipped_cnt + 1;
                CONTINUE;
            END IF;

            v_daily_rate    := ROUND (rec.ABASIC / 30, 2);
            v_total_benefit := ROUND (v_service_years * (rec.ABASIC / 30) * v_entitled_days);
            v_stamp_amt     := CASE WHEN v_total_benefit > c_stamp_amount THEN c_stamp_amount ELSE 0 END;
            v_payable_amt   := v_total_benefit - v_stamp_amt;

            -- Clean up any previous TEMP test row for this employee before Final Submit
            DELETE FROM HRM.EMP_SERVICE_BENEFIT
             WHERE EMP_ID = rec.EMP_ID
               AND RECORD_TYPE = 'TEMP';

            INSERT INTO HRM.EMP_SERVICE_BENEFIT (
                EMP_ID,
                EMP_CODE,
                END_NO,
                DPT_ID,
                DSG_ID,
                EMP_NAME,
                DESIG_NAME,
                SEC_NAME,
                ENDED_STATUS,
                JOINING_DATE,
                LAST_WORKING_DAY,
                SERVICE_YEARS,
                AGROSS,
                ABASIC,
                DAILY_WAGES_RATE,
                ENTITLED_DAYS,
                TOTAL_BENEFIT,
                STAMP_AMT,
                PAYABLE_AMT,
                RECORD_TYPE,
                BENEFIT_STATUS,
                PROCESS_DATE,
                PROCESSED_BY,
                FINALIZED_DATE,
                FINALIZED_BY,
                REMARKS)
            VALUES (
                rec.EMP_ID,
                rec.EMP_CODE,
                rec.END_NO,
                rec.DPT_ID,
                rec.DSG_ID,
                rec.EMP_NAME,
                rec.DESIG_NAME,
                rec.SEC_NAME,
                rec.ENDED_STATUS,
                rec.JOINING_DATE,
                rec.LAST_WORKING_DAY,
                v_service_years,
                rec.AGROSS,
                rec.ABASIC,
                v_daily_rate,
                v_entitled_days,
                v_total_benefit,
                v_stamp_amt,
                v_payable_amt,
                'FINAL',
                'FINAL',
                SYSDATE,
                v_user,
                SYSDATE,
                v_user,
                rec.REMARKS);

            p_processed_cnt := p_processed_cnt + 1;
        END LOOP;
    END process_final;

    PROCEDURE finalize_temp (
        p_sb_id   IN NUMBER,
        p_user    IN VARCHAR2 DEFAULT NULL)
    IS
        v_user            VARCHAR2 (200) := get_current_user (p_user);
        v_emp_id          NUMBER;
        v_rec_type        VARCHAR2 (10);
        v_found_ended     BOOLEAN := FALSE;
        v_service_years   NUMBER;
        v_entitled_days   NUMBER;
        v_daily_rate      NUMBER;
        v_total_benefit   NUMBER;
        v_stamp_amt       NUMBER;
        v_payable_amt     NUMBER;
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

        -- Verify employee is actually ended / terminated in HRM.EMP_ENDED
        FOR rec IN (
            SELECT ed.END_NO,
                   v.EMP_CODE,
                   v.DPT_ID,
                   v.DSG_ID,
                   v.EMP_F_NAME AS EMP_NAME,
                   v.DESIG_NAME,
                   v.SEC_NAME,
                   ed.ENDED_STATUS,
                   v.EMP_JOINING_DATE AS JOINING_DATE,
                   ed.ENDED_DATE AS LAST_WORKING_DAY,
                   NVL (v.AGROSS, 0) AS AGROSS,
                   NVL (v.ABASIC, 0) AS ABASIC,
                   ed.REMARKS
              FROM HRM.EMP_ENDED ed
                   INNER JOIN HRM.V_EMP_INFO v
                       ON v.EMP_ID = ed.EMP_ID
             WHERE v.EMP_ID = v_emp_id
        )
        LOOP
            v_found_ended   := TRUE;
            v_service_years := get_service_years (rec.JOINING_DATE, rec.LAST_WORKING_DAY);
            v_entitled_days := get_entitled_days (v_service_years);

            IF v_service_years < 1 OR rec.ABASIC <= 0
            THEN
                RAISE_APPLICATION_ERROR (
                    -20002,
                    'Employee is not eligible for Final Service Benefit (service years < 1 or ABASIC <= 0).');
            END IF;

            v_daily_rate    := ROUND (rec.ABASIC / 30, 2);
            v_total_benefit := ROUND (v_service_years * (rec.ABASIC / 30) * v_entitled_days);
            v_stamp_amt     := CASE WHEN v_total_benefit > c_stamp_amount THEN c_stamp_amount ELSE 0 END;
            v_payable_amt   := v_total_benefit - v_stamp_amt;

            UPDATE HRM.EMP_SERVICE_BENEFIT
               SET END_NO           = rec.END_NO,
                   EMP_CODE         = rec.EMP_CODE,
                   DPT_ID           = rec.DPT_ID,
                   DSG_ID           = rec.DSG_ID,
                   EMP_NAME         = rec.EMP_NAME,
                   DESIG_NAME       = rec.DESIG_NAME,
                   SEC_NAME         = rec.SEC_NAME,
                   ENDED_STATUS     = rec.ENDED_STATUS,
                   JOINING_DATE     = rec.JOINING_DATE,
                   LAST_WORKING_DAY = rec.LAST_WORKING_DAY,
                   SERVICE_YEARS    = v_service_years,
                   AGROSS           = rec.AGROSS,
                   ABASIC           = rec.ABASIC,
                   DAILY_WAGES_RATE = v_daily_rate,
                   ENTITLED_DAYS    = v_entitled_days,
                   TOTAL_BENEFIT    = v_total_benefit,
                   STAMP_AMT        = v_stamp_amt,
                   PAYABLE_AMT      = v_payable_amt,
                   RECORD_TYPE      = 'FINAL',
                   BENEFIT_STATUS   = 'FINAL',
                   FINALIZED_DATE   = SYSDATE,
                   FINALIZED_BY     = v_user,
                   REMARKS          = rec.REMARKS
             WHERE SB_ID = p_sb_id;
        END LOOP;

        IF NOT v_found_ended
        THEN
            RAISE_APPLICATION_ERROR (
                -20006,
                'Cannot Final Submit: employee has not ended or been terminated (not found in EMP_ENDED).');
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

    PROCEDURE render_report (
        p_from_date      IN DATE DEFAULT NULL,
        p_to_date        IN DATE DEFAULT NULL,
        p_dpt_id         IN NUMBER DEFAULT NULL,
        p_ended_status   IN VARCHAR2 DEFAULT NULL,
        p_emp_id         IN NUMBER DEFAULT NULL,
        p_record_type    IN VARCHAR2 DEFAULT 'FINAL')
    IS
        v_period_label    VARCHAR2 (100);
        v_mode            VARCHAR2 (20) := UPPER (NVL (p_record_type, 'FINAL'));
        v_section_count   PLS_INTEGER := 0;
        v_sl              PLS_INTEGER;
        v_sec_total_ben   NUMBER;
        v_sec_total_pay   NUMBER;

        PROCEDURE print_styles
        IS
        BEGIN
            htp.p ('<style id="sb-report-style">');
            htp.p ('  .sb-toolbar { margin: 0 0 14px 0; display: flex; gap: 10px; align-items: center; }');
            htp.p ('  .sb-btn-print { background: #1d4ed8; color: #fff; border: none; padding: 7px 16px; font-size: 13px; font-weight: 600; border-radius: 4px; cursor: pointer; }');
            htp.p ('  .sb-btn-print:hover { background: #1e40af; }');
            htp.p ('  .sb-btn-preview { background: #0f766e; color: #fff; border: none; padding: 7px 16px; font-size: 13px; font-weight: 600; border-radius: 4px; cursor: pointer; }');
            htp.p ('  .sb-btn-preview:hover { background: #115e59; }');
            htp.p ('  .sb-badge-temp { background: #fef3c7; color: #92400e; border: 1px solid #f59e0b; padding: 4px 10px; font-size: 12px; font-weight: 700; border-radius: 4px; }');
            htp.p ('  .sb-temp-note { text-align: center; color: #b45309; font-size: 12px; font-weight: 700; margin-bottom: 6px; letter-spacing: 0.4px; }');
            htp.p ('  .sb-sheet { font-family: Arial, Helvetica, sans-serif; color: #000; background: #fff; padding: 14px 18px; margin-bottom: 24px; display: flex; flex-direction: column; min-height: 185mm; box-sizing: border-box; }');
            htp.p ('  .sb-sheet-break { page-break-before: always; break-before: page; }');
            htp.p ('  .sb-header { text-align: center; margin-bottom: 14px; line-height: 1.35; }');
            htp.p ('  .sb-company { font-size: 15px; font-weight: 700; }');
            htp.p ('  .sb-title { font-size: 14px; font-weight: 700; }');
            htp.p ('  .sb-period { font-size: 13px; font-weight: 700; }');
            htp.p ('  .sb-section-label { font-size: 13px; font-weight: 700; margin: 10px 0 8px 28px; }');
            htp.p ('  .sb-table { width: 100%; border-collapse: collapse; border: 1.5px solid #000; font-size: 12px; }');
            htp.p ('  .sb-table th, .sb-table td { border: 1px solid #000; padding: 6px 5px; vertical-align: middle; }');
            htp.p ('  .sb-table th { font-weight: 700; text-align: center; background: #fff; line-height: 1.25; }');
            htp.p ('  .sb-table td { text-align: center; height: 42px; }');
            htp.p ('  .sb-table td.sb-left { text-align: left; padding-left: 7px; }');
            htp.p ('  .sb-table td.sb-bold { font-weight: 700; }');
            htp.p ('  .sb-table tr.sb-total-row td { border-top: 2px solid #000; font-weight: 700; height: 28px; }');
            htp.p ('  .sb-sig-cell { min-width: 95px; }');
            htp.p ('  .sb-footer { display: flex; justify-content: space-between; margin: auto 36px 8px 36px; padding-top: 44px; page-break-inside: avoid; break-inside: avoid; }');
            htp.p ('  .sb-sig-block { width: 150px; text-align: left; }');
            htp.p ('  .sb-sig-line { border-top: 1px solid #000; padding-top: 4px; font-size: 12px; font-weight: 700; }');
            htp.p ('  .sb-empty { padding: 28px; text-align: center; font-family: Arial, sans-serif; color: #555; border: 1px dashed #bbb; background: #fafafa; }');
            htp.p ('  @media print {');
            htp.p ('    @page { size: A4 landscape; margin: 10mm; }');
            htp.p ('    .no-print, .t-Header, .t-Body-nav, .t-Footer, .t-BreadcrumbRegion, .t-Region-header { display: none !important; }');
            htp.p ('    body, .t-Body-main, .t-Body-content, .t-Region-body { margin: 0 !important; padding: 0 !important; background: #fff !important; }');
            htp.p ('    .sb-sheet { padding: 0; margin: 0; min-height: 185mm; }');
            htp.p ('  }');
            htp.p ('</style>');
            htp.p ('<script>');
            htp.p ('  function sbOpenPrintPreview(autoPrint) {');
            htp.p ('    var area = document.getElementById("sb-print-area");');
            htp.p ('    var styleEl = document.getElementById("sb-report-style");');
            htp.p ('    if (!area) { window.print(); return; }');
            htp.p ('    var w = window.open("", "_blank", "width=1200,height=800");');
            htp.p ('    w.document.open();');
            htp.p ('    w.document.write("<!DOCTYPE html><html><head><meta charset=\"UTF-8\"><title>Service Benefit Sheet - Print Preview</title>");');
            htp.p ('    if (styleEl) { w.document.write("<style>" + styleEl.innerHTML + "</style>"); }');
            htp.p ('    w.document.write("<style>body{margin:16px;background:#e5e7eb;} .sb-sheet{box-shadow:0 2px 8px rgba(0,0,0,0.12);max-width:1120px;margin:0 auto 24px auto;} .sb-pv-bar{max-width:1120px;margin:0 auto 12px auto;display:flex;gap:8px;} @media print{body{margin:0;background:#fff;} .sb-sheet{box-shadow:none;max-width:none;margin:0;}}</style>");');
            htp.p ('    w.document.write("</head><body>");');
            htp.p ('    w.document.write("<div class=\"sb-pv-bar no-print\"><button type=\"button\" class=\"sb-btn-print\" onclick=\"window.print();\">Print Now</button><button type=\"button\" class=\"sb-btn-preview\" onclick=\"window.close();\">Close</button></div>");');
            htp.p ('    w.document.write(area.innerHTML);');
            htp.p ('    w.document.write("</body></html>");');
            htp.p ('    w.document.close();');
            htp.p ('    if (autoPrint) { w.focus(); setTimeout(function(){ w.print(); }, 250); }');
            htp.p ('  }');
            htp.p ('</script>');
        END print_styles;

        PROCEDURE open_section_sheet (
            p_sec_name   IN VARCHAR2,
            p_is_first   IN BOOLEAN)
        IS
        BEGIN
            IF p_is_first
            THEN
                htp.p ('<div class="sb-sheet">');
            ELSE
                htp.p ('<div class="sb-sheet sb-sheet-break">');
            END IF;

            IF v_mode = 'TEMP'
            THEN
                htp.p ('  <div class="sb-temp-note">*** TEMPORARY / TEST CALCULATION — NOT FINAL SUBMITTED ***</div>');
            END IF;

            htp.p ('  <div class="sb-header">');
            htp.p ('    <div class="sb-company">' || htf.escape_sc (c_company_name) || '</div>');
            htp.p ('    <div class="sb-title">Service Benefit Sheet</div>');
            htp.p ('    <div class="sb-period">' || htf.escape_sc (v_period_label) || '</div>');
            htp.p ('  </div>');
            htp.p ('  <div class="sb-section-label">Section : ' || htf.escape_sc (NVL (p_sec_name, 'N/A')) || '</div>');
            htp.p ('  <table class="sb-table">');
            htp.p ('    <thead>');
            htp.p ('      <tr>');
            htp.p ('        <th style="width:3%;">SL</th>');
            htp.p ('        <th style="width:6%;">Card No</th>');
            htp.p ('        <th style="width:13%;">Name<br/>Designation</th>');
            htp.p ('        <th style="width:8%;">Joining Date</th>');
            htp.p ('        <th style="width:8%;">Last Working<br/>Day</th>');
            htp.p ('        <th style="width:8%;">Service<br/>Length<br/>(Completed<br/>Years)</th>');
            htp.p ('        <th style="width:7%;">Gross Salary</th>');
            htp.p ('        <th style="width:7%;">Basic Salary</th>');
            htp.p ('        <th style="width:9%;">Daily Wages Rate<br/>(Basic &divide; 30)</th>');
            htp.p ('        <th style="width:7%;">Entitled<br/>Days / Year</th>');
            htp.p ('        <th style="width:8%;">Total Service<br/>Benefit</th>');
            htp.p ('        <th style="width:4%;">Stamp</th>');
            htp.p ('        <th style="width:8%;">Payable<br/>Amount</th>');
            htp.p ('        <th class="sb-sig-cell" style="width:10%;">Signature</th>');
            htp.p ('      </tr>');
            htp.p ('    </thead>');
            htp.p ('    <tbody>');
        END open_section_sheet;

        PROCEDURE print_row (
            p_sl              IN NUMBER,
            p_emp_code        IN VARCHAR2,
            p_emp_name        IN VARCHAR2,
            p_desig_name      IN VARCHAR2,
            p_joining_date    IN DATE,
            p_lwd             IN DATE,
            p_service_years   IN NUMBER,
            p_agross          IN NUMBER,
            p_abasic          IN NUMBER,
            p_daily_rate      IN NUMBER,
            p_entitled_days   IN NUMBER,
            p_total_benefit   IN NUMBER,
            p_stamp_amt       IN NUMBER,
            p_payable_amt     IN NUMBER)
        IS
        BEGIN
            htp.p ('      <tr>');
            htp.p ('        <td class="sb-bold">' || p_sl || '</td>');
            htp.p ('        <td class="sb-bold">' || htf.escape_sc (p_emp_code) || '</td>');
            htp.p ('        <td class="sb-left">'
                   || htf.escape_sc (p_emp_name)
                   || CASE
                          WHEN p_desig_name IS NOT NULL
                          THEN
                              '<br/>' || htf.escape_sc (p_desig_name)
                          ELSE
                              ''
                      END
                   || '</td>');
            htp.p ('        <td>' || TO_CHAR (p_joining_date, 'DD-MON-YYYY') || '</td>');
            htp.p ('        <td>' || TO_CHAR (p_lwd, 'DD-MON-YYYY') || '</td>');
            htp.p ('        <td>' || p_service_years || '</td>');
            htp.p ('        <td>' || TO_CHAR (p_agross, 'FM999,999,990') || '</td>');
            htp.p ('        <td>' || TO_CHAR (p_abasic, 'FM999,999,990') || '</td>');
            htp.p ('        <td>' || TO_CHAR (p_daily_rate, 'FM999,999,990.00') || '</td>');
            htp.p ('        <td>' || p_entitled_days || '</td>');
            htp.p ('        <td class="sb-bold">' || TO_CHAR (p_total_benefit, 'FM999,999,990') || '</td>');
            htp.p ('        <td>' || TO_CHAR (p_stamp_amt, 'FM999,999,990') || '</td>');
            htp.p ('        <td class="sb-bold">' || TO_CHAR (p_payable_amt, 'FM999,999,990') || '</td>');
            htp.p ('        <td></td>');
            htp.p ('      </tr>');
        END print_row;

        PROCEDURE close_section_sheet (
            p_total_benefit   IN NUMBER,
            p_total_payable   IN NUMBER)
        IS
        BEGIN
            htp.p ('      <tr class="sb-total-row">');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td>TOTAL</td>');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td>' || TO_CHAR (p_total_benefit, 'FM999,999,990') || '</td>');
            htp.p ('        <td></td>');
            htp.p ('        <td>' || TO_CHAR (p_total_payable, 'FM999,999,990') || '</td>');
            htp.p ('        <td></td>');
            htp.p ('      </tr>');
            htp.p ('    </tbody>');
            htp.p ('  </table>');
            htp.p ('  <div class="sb-footer">');
            htp.p ('    <div class="sb-sig-block"><div class="sb-sig-line">Prepared by</div></div>');
            htp.p ('    <div class="sb-sig-block"><div class="sb-sig-line">Checked by</div></div>');
            htp.p ('    <div class="sb-sig-block"><div class="sb-sig-line">Manager Accounts</div></div>');
            htp.p ('    <div class="sb-sig-block"><div class="sb-sig-line">Managing Director</div></div>');
            htp.p ('  </div>');
            htp.p ('</div>');
        END close_section_sheet;
    BEGIN
        IF p_from_date IS NOT NULL AND p_to_date IS NOT NULL AND TRUNC (p_from_date) != TRUNC (p_to_date)
        THEN
            v_period_label :=
                'Period : ' || TO_CHAR (p_from_date, 'DD-MON-YYYY') || ' to ' || TO_CHAR (p_to_date, 'DD-MON-YYYY');
        ELSE
            v_period_label :=
                'Period : As on ' || TO_CHAR (COALESCE (p_to_date, p_from_date, SYSDATE), 'DD-MON-YYYY');
        END IF;

        print_styles;

        htp.p ('<div class="sb-toolbar no-print">');
        htp.p ('  <button type="button" class="sb-btn-preview" onclick="sbOpenPrintPreview(false);">Print Preview</button>');
        htp.p ('  <button type="button" class="sb-btn-print" onclick="sbOpenPrintPreview(true);">Print Service Benefit Sheet</button>');
        IF v_mode = 'TEMP'
        THEN
            htp.p ('  <span class="sb-badge-temp">TEMPORARY / TEST CALCULATION</span>');
        ELSIF v_mode = 'ELIGIBLE'
        THEN
            htp.p ('  <span class="sb-badge-temp">PREVIEW (Ended / Terminated — Not Yet Final Submitted)</span>');
        END IF;
        htp.p ('</div>');
        htp.p ('<div id="sb-print-area">');

        IF v_mode = 'ELIGIBLE'
        THEN
            FOR sec IN (
                SELECT DISTINCT DPT_ID, NVL (SEC_NAME, 'N/A') AS SEC_NAME
                  FROM HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE
                 WHERE (p_from_date IS NULL OR TRUNC (LAST_WORKING_DAY) >= TRUNC (p_from_date))
                   AND (p_to_date IS NULL OR TRUNC (LAST_WORKING_DAY) <= TRUNC (p_to_date))
                   AND (p_dpt_id IS NULL OR DPT_ID = p_dpt_id)
                   AND (p_ended_status IS NULL OR ENDED_STATUS = p_ended_status)
                   AND (p_emp_id IS NULL OR EMP_ID = p_emp_id)
                 ORDER BY NVL (SEC_NAME, 'N/A')
            )
            LOOP
                v_section_count := v_section_count + 1;
                v_sl            := 0;
                v_sec_total_ben := 0;
                v_sec_total_pay := 0;

                open_section_sheet (sec.SEC_NAME, v_section_count = 1);

                FOR emp IN (
                    SELECT EMP_CODE,
                           EMP_NAME,
                           DESIG_NAME,
                           JOINING_DATE,
                           LAST_WORKING_DAY,
                           SERVICE_YEARS,
                           AGROSS,
                           ABASIC,
                           DAILY_WAGES_RATE,
                           ENTITLED_DAYS,
                           TOTAL_BENEFIT,
                           STAMP_AMT,
                           PAYABLE_AMT
                      FROM HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE
                     WHERE NVL (DPT_ID, -1) = NVL (sec.DPT_ID, -1)
                       AND (p_from_date IS NULL OR TRUNC (LAST_WORKING_DAY) >= TRUNC (p_from_date))
                       AND (p_to_date IS NULL OR TRUNC (LAST_WORKING_DAY) <= TRUNC (p_to_date))
                       AND (p_ended_status IS NULL OR ENDED_STATUS = p_ended_status)
                       AND (p_emp_id IS NULL OR EMP_ID = p_emp_id)
                     ORDER BY LAST_WORKING_DAY ASC, EMP_CODE ASC
                )
                LOOP
                    v_sl            := v_sl + 1;
                    v_sec_total_ben := v_sec_total_ben + emp.TOTAL_BENEFIT;
                    v_sec_total_pay := v_sec_total_pay + emp.PAYABLE_AMT;

                    print_row (
                        v_sl,
                        emp.EMP_CODE,
                        emp.EMP_NAME,
                        emp.DESIG_NAME,
                        emp.JOINING_DATE,
                        emp.LAST_WORKING_DAY,
                        emp.SERVICE_YEARS,
                        emp.AGROSS,
                        emp.ABASIC,
                        emp.DAILY_WAGES_RATE,
                        emp.ENTITLED_DAYS,
                        emp.TOTAL_BENEFIT,
                        emp.STAMP_AMT,
                        emp.PAYABLE_AMT);
                END LOOP;

                close_section_sheet (v_sec_total_ben, v_sec_total_pay);
            END LOOP;
        ELSE
            -- Renders FINAL (official ended/terminated) or TEMP (test calculations)
            FOR sec IN (
                SELECT DISTINCT DPT_ID, NVL (SEC_NAME, 'N/A') AS SEC_NAME
                  FROM HRM.V_EMP_SERVICE_BENEFIT
                 WHERE RECORD_TYPE = v_mode
                   AND (p_from_date IS NULL OR TRUNC (LAST_WORKING_DAY) >= TRUNC (p_from_date))
                   AND (p_to_date IS NULL OR TRUNC (LAST_WORKING_DAY) <= TRUNC (p_to_date))
                   AND (p_dpt_id IS NULL OR DPT_ID = p_dpt_id)
                   AND (p_ended_status IS NULL OR ENDED_STATUS = p_ended_status)
                   AND (p_emp_id IS NULL OR EMP_ID = p_emp_id)
                 ORDER BY NVL (SEC_NAME, 'N/A')
            )
            LOOP
                v_section_count := v_section_count + 1;
                v_sl            := 0;
                v_sec_total_ben := 0;
                v_sec_total_pay := 0;

                open_section_sheet (sec.SEC_NAME, v_section_count = 1);

                FOR emp IN (
                    SELECT EMP_CODE,
                           EMP_NAME,
                           DESIG_NAME,
                           JOINING_DATE,
                           LAST_WORKING_DAY,
                           SERVICE_YEARS,
                           AGROSS,
                           ABASIC,
                           DAILY_WAGES_RATE,
                           ENTITLED_DAYS,
                           TOTAL_BENEFIT,
                           STAMP_AMT,
                           PAYABLE_AMT
                      FROM HRM.V_EMP_SERVICE_BENEFIT
                     WHERE RECORD_TYPE = v_mode
                       AND NVL (DPT_ID, -1) = NVL (sec.DPT_ID, -1)
                       AND (p_from_date IS NULL OR TRUNC (LAST_WORKING_DAY) >= TRUNC (p_from_date))
                       AND (p_to_date IS NULL OR TRUNC (LAST_WORKING_DAY) <= TRUNC (p_to_date))
                       AND (p_ended_status IS NULL OR ENDED_STATUS = p_ended_status)
                       AND (p_emp_id IS NULL OR EMP_ID = p_emp_id)
                     ORDER BY LAST_WORKING_DAY ASC, EMP_CODE ASC
                )
                LOOP
                    v_sl            := v_sl + 1;
                    v_sec_total_ben := v_sec_total_ben + emp.TOTAL_BENEFIT;
                    v_sec_total_pay := v_sec_total_pay + emp.PAYABLE_AMT;

                    print_row (
                        v_sl,
                        emp.EMP_CODE,
                        emp.EMP_NAME,
                        emp.DESIG_NAME,
                        emp.JOINING_DATE,
                        emp.LAST_WORKING_DAY,
                        emp.SERVICE_YEARS,
                        emp.AGROSS,
                        emp.ABASIC,
                        emp.DAILY_WAGES_RATE,
                        emp.ENTITLED_DAYS,
                        emp.TOTAL_BENEFIT,
                        emp.STAMP_AMT,
                        emp.PAYABLE_AMT);
                END LOOP;

                close_section_sheet (v_sec_total_ben, v_sec_total_pay);
            END LOOP;
        END IF;

        IF v_section_count = 0
        THEN
            htp.p ('<div class="sb-empty">No service benefit records found for the selected date range and filters.</div>');
        END IF;

        htp.p ('</div>');
    END render_report;
END PKG_SERVICE_BENEFIT;
/
