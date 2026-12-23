/* ============================================================================
   02_V_EMP_SERVICE_BENEFIT.sql
   Views for:
   1. HRM.V_EMP_SERVICE_BENEFIT          - All processed TEMP & FINAL records
                                           (includes Option 1, Option 2 & Notice Pay)
   2. HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE - Active employees stored in
                                           HRM.EMP_SB_EMPLOYEE who are not yet
                                           finalized. Computes Option 1 (Page 101),
                                           Option 2 (Page 102), and Notice Pay
                                           (Page 103).

   Calculation Rules:
   - Service Benefit (Option 1 — Page 101 & Option 2 — Page 102):
       * < 3 months           : Not eligible for Service Benefit (0)
       * 3 to 11 months       : Option 1 = Treated as 1 year -> 7 days
                                           ROUND(1 * (ABASIC / 30) * 7)
                                Option 2 = 1 Month Basic Salary (ROUND(ABASIC))
       * 1-3 completed years  : Option 1 = 7 days / year
       * 4-9 completed years  : Option 1 = 15 days / year
       * 10+ completed years  : Option 1 = 30 days / year
       * >= 1 completed year  : Option 2 = Completed Years * Basic Salary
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
   ============================================================================ */

CREATE OR REPLACE FORCE VIEW HRM.V_EMP_SERVICE_BENEFIT
AS
    SELECT sb.SB_ID,
           NVL (sb.SB_EMP_ID, sbe.SB_EMP_ID) AS SB_EMP_ID,
           sb.EMP_ID,
           sb.EMP_CODE,
           sb.END_NO,
           sb.DPT_ID,
           sb.DSG_ID,
           sb.EMP_NAME,
           sb.DESIG_NAME,
           sb.SEC_NAME,
           NVL (UPPER (TRIM (prd.TYPE)), 'F') AS DEPT_TYPE,
           sb.ENDED_STATUS,
           NVL (emp.EMP_STATUS, 'I') AS EMP_STATUS,
           sbe.STATUS AS QUEUE_STATUS,
           CASE
               WHEN sbe.SB_EMP_ID IS NOT NULL AND NVL (emp.EMP_STATUS, 'I') = 'A'
               THEN
                   'Y'
               ELSE
                   'N'
           END
               AS IS_ELIGIBLE_FINAL,
           sb.JOINING_DATE,
           sb.LAST_WORKING_DAY,
           sb.SERVICE_MONTHS,
           sb.SERVICE_YEARS,
           sb.AGROSS,
           sb.ABASIC,
           sb.DAILY_WAGES_RATE,
           sb.ENTITLED_DAYS,
           sb.TOTAL_BENEFIT,
           sb.STAMP_AMT,
           sb.PAYABLE_AMT,
           sb.OPT2_TOTAL_BENEFIT,
           sb.OPT2_STAMP_AMT,
           sb.OPT2_PAYABLE_AMT,
           sb.NOTICE_PAY_MONTHS,
           sb.NOTICE_TOTAL_SALARY,
           sb.NOTICE_STAMP_AMT,
           sb.NOTICE_NET_PAY,
           sb.RECORD_TYPE,
           sb.BENEFIT_STATUS,
           sb.PROCESS_DATE,
           sb.PROCESSED_BY,
           sb.FINALIZED_DATE,
           sb.FINALIZED_BY,
           sb.PAID_DATE,
           sb.PAID_BY,
           NVL (sb.REMARKS, sbe.REMARKS) AS REMARKS
      FROM HRM.EMP_SERVICE_BENEFIT sb
           LEFT JOIN HRM.PR_EMPLOYEE_LIST emp
               ON emp.EMP_ID = sb.EMP_ID
           LEFT JOIN HRM.PR_DEPARTMENT prd
               ON prd.DPT_ID = emp.SEC_ID
           LEFT JOIN HRM.EMP_SB_EMPLOYEE sbe
               ON sbe.EMP_ID = sb.EMP_ID
              AND sbe.STATUS != 'CANCELLED';

CREATE OR REPLACE FORCE VIEW HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE
AS
    SELECT calc.SB_EMP_ID,
           calc.EMP_ID,
           calc.EMP_CODE,
           calc.DPT_ID,
           calc.DSG_ID,
           calc.EMP_NAME,
           calc.DESIG_NAME,
           calc.SEC_NAME,
           calc.DEPT_TYPE,
           calc.ENDED_STATUS,
           calc.EMP_STATUS,
           calc.QUEUE_STATUS,
           calc.JOINING_DATE,
           calc.LAST_WORKING_DAY,
           calc.SERVICE_MONTHS,
           calc.SERVICE_YEARS,
           calc.AGROSS,
           calc.ABASIC,
           ROUND (calc.ABASIC / 30, 2) AS DAILY_WAGES_RATE,
           calc.ENTITLED_DAYS,
           calc.TOTAL_BENEFIT,
           CASE WHEN calc.TOTAL_BENEFIT > 10 THEN 10 ELSE 0 END AS STAMP_AMT,
           calc.TOTAL_BENEFIT - CASE WHEN calc.TOTAL_BENEFIT > 10 THEN 10 ELSE 0 END
               AS PAYABLE_AMT,
           calc.OPT2_TOTAL_BENEFIT,
           CASE WHEN calc.OPT2_TOTAL_BENEFIT > 10 THEN 10 ELSE 0 END AS OPT2_STAMP_AMT,
           calc.OPT2_TOTAL_BENEFIT - CASE WHEN calc.OPT2_TOTAL_BENEFIT > 10 THEN 10 ELSE 0 END
               AS OPT2_PAYABLE_AMT,
           calc.NOTICE_PAY_MONTHS,
           calc.NOTICE_TOTAL_SALARY,
           CASE WHEN calc.NOTICE_TOTAL_SALARY > 10 THEN 10 ELSE 0 END AS NOTICE_STAMP_AMT,
           calc.NOTICE_TOTAL_SALARY - CASE WHEN calc.NOTICE_TOTAL_SALARY > 10 THEN 10 ELSE 0 END
               AS NOTICE_NET_PAY,
           calc.REMARKS
      FROM (SELECT base.*,
                   CASE
                       WHEN base.SERVICE_MONTHS < 3
                       THEN
                           0
                       WHEN base.SERVICE_YEARS = 0 AND base.SERVICE_MONTHS BETWEEN 3 AND 11
                       THEN
                           ROUND (1 * (base.ABASIC / 30) * 7)
                       ELSE
                           ROUND (base.SERVICE_YEARS * (base.ABASIC / 30) * base.ENTITLED_DAYS)
                   END
                       AS TOTAL_BENEFIT,
                   CASE
                       WHEN base.SERVICE_MONTHS < 3
                       THEN
                           0
                       WHEN base.SERVICE_YEARS = 0 AND base.SERVICE_MONTHS BETWEEN 3 AND 11
                       THEN
                           ROUND (base.ABASIC)
                       ELSE
                           ROUND (base.SERVICE_YEARS * base.ABASIC)
                   END
                       AS OPT2_TOTAL_BENEFIT,
                   2 AS NOTICE_PAY_MONTHS,
                   ROUND (base.ABASIC * 2) AS NOTICE_TOTAL_SALARY
              FROM (SELECT sbe.SB_EMP_ID,
                           v.EMP_ID,
                           v.EMP_CODE,
                           v.DPT_ID,
                           v.DSG_ID,
                           v.EMP_F_NAME AS EMP_NAME,
                           v.DESIG_NAME,
                           v.SEC_NAME,
                           NVL (UPPER (TRIM (prd.TYPE)), 'F') AS DEPT_TYPE,
                           sbe.ENDED_STATUS,
                           v.EMP_STATUS,
                           sbe.STATUS AS QUEUE_STATUS,
                           v.EMP_JOINING_DATE AS JOINING_DATE,
                           sbe.LAST_WORKING_DAY,
                           FLOOR (MONTHS_BETWEEN (sbe.LAST_WORKING_DAY, v.EMP_JOINING_DATE))
                               AS SERVICE_MONTHS,
                           FLOOR (MONTHS_BETWEEN (sbe.LAST_WORKING_DAY, v.EMP_JOINING_DATE) / 12)
                               AS SERVICE_YEARS,
                           CASE
                               WHEN UPPER (TRIM (NVL (prd.TYPE, 'F'))) = 'P' THEN 9000
                               ELSE NVL (v.AGROSS, 0)
                           END
                               AS AGROSS,
                           CASE
                               WHEN UPPER (TRIM (NVL (prd.TYPE, 'F'))) = 'P' THEN 9000
                               ELSE NVL (v.ABASIC, 0)
                           END
                               AS ABASIC,
                           CASE
                               WHEN FLOOR (MONTHS_BETWEEN (sbe.LAST_WORKING_DAY, v.EMP_JOINING_DATE) / 12) >= 10
                               THEN
                                   30
                               WHEN FLOOR (MONTHS_BETWEEN (sbe.LAST_WORKING_DAY, v.EMP_JOINING_DATE) / 12) >= 4
                               THEN
                                   15
                               WHEN FLOOR (MONTHS_BETWEEN (sbe.LAST_WORKING_DAY, v.EMP_JOINING_DATE) / 12) >= 1
                               THEN
                                   7
                               WHEN FLOOR (MONTHS_BETWEEN (sbe.LAST_WORKING_DAY, v.EMP_JOINING_DATE)) BETWEEN 3 AND 11
                               THEN
                                   7
                               ELSE
                                   0
                           END
                               AS ENTITLED_DAYS,
                           sbe.REMARKS
                      FROM HRM.EMP_SB_EMPLOYEE sbe
                           INNER JOIN HRM.V_EMP_INFO v
                               ON v.EMP_ID = sbe.EMP_ID
                           INNER JOIN HRM.PR_EMPLOYEE_LIST pel
                               ON pel.EMP_ID = v.EMP_ID
                           LEFT JOIN HRM.PR_DEPARTMENT prd
                               ON prd.DPT_ID = pel.SEC_ID
                     WHERE     sbe.STATUS IN ('PENDING', 'CALCULATED')
                           AND NVL (v.EMP_STATUS, 'I') = 'A'
                           AND v.EMP_JOINING_DATE IS NOT NULL
                           AND sbe.LAST_WORKING_DAY IS NOT NULL
                           AND sbe.LAST_WORKING_DAY >= v.EMP_JOINING_DATE
                           AND (UPPER (TRIM (NVL (prd.TYPE, 'F'))) = 'P' OR NVL (v.ABASIC, 0) > 0)
                           AND NOT EXISTS
                                   (SELECT 1
                                      FROM HRM.EMP_ENDED ed
                                     WHERE ed.EMP_ID = v.EMP_ID)
                           AND NOT EXISTS
                                   (SELECT 1
                                      FROM HRM.EMP_SERVICE_BENEFIT sb
                                     WHERE sb.EMP_ID = v.EMP_ID
                                       AND sb.RECORD_TYPE = 'FINAL')) base) calc;
