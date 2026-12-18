/* ============================================================================
   02_V_EMP_SERVICE_BENEFIT.sql
   Views for:
   1. HRM.V_EMP_SERVICE_BENEFIT          - All processed TEMP & FINAL records
   2. HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE - Ended/terminated employees eligible
                                           for FINAL service benefit (not yet
                                           finalized)
   ============================================================================ */

CREATE OR REPLACE FORCE VIEW HRM.V_EMP_SERVICE_BENEFIT
AS
    SELECT sb.SB_ID,
           sb.EMP_ID,
           sb.EMP_CODE,
           sb.END_NO,
           sb.DPT_ID,
           sb.DSG_ID,
           sb.EMP_NAME,
           sb.DESIG_NAME,
           sb.SEC_NAME,
           sb.ENDED_STATUS,
           CASE WHEN ed.EMP_ID IS NOT NULL THEN 'Y' ELSE 'N' END AS IS_ENDED,
           sb.JOINING_DATE,
           sb.LAST_WORKING_DAY,
           sb.SERVICE_YEARS,
           sb.AGROSS,
           sb.ABASIC,
           sb.DAILY_WAGES_RATE,
           sb.ENTITLED_DAYS,
           sb.TOTAL_BENEFIT,
           sb.STAMP_AMT,
           sb.PAYABLE_AMT,
           sb.RECORD_TYPE,
           sb.BENEFIT_STATUS,
           sb.PROCESS_DATE,
           sb.PROCESSED_BY,
           sb.FINALIZED_DATE,
           sb.FINALIZED_BY,
           sb.PAID_DATE,
           sb.PAID_BY,
           NVL (sb.REMARKS, ed.REMARKS) AS REMARKS
      FROM HRM.EMP_SERVICE_BENEFIT sb
           LEFT JOIN HRM.EMP_ENDED ed
               ON ed.EMP_ID = sb.EMP_ID;

CREATE OR REPLACE FORCE VIEW HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE
AS
    SELECT base.END_NO,
           base.EMP_ID,
           base.EMP_CODE,
           base.DPT_ID,
           base.DSG_ID,
           base.EMP_NAME,
           base.DESIG_NAME,
           base.SEC_NAME,
           base.ENDED_STATUS,
           base.EMP_STATUS,
           base.JOINING_DATE,
           base.LAST_WORKING_DAY,
           base.SERVICE_YEARS,
           base.AGROSS,
           base.ABASIC,
           ROUND (base.ABASIC / 30, 2) AS DAILY_WAGES_RATE,
           base.ENTITLED_DAYS,
           ROUND (base.SERVICE_YEARS * (base.ABASIC / 30) * base.ENTITLED_DAYS)
               AS TOTAL_BENEFIT,
           CASE
               WHEN ROUND (base.SERVICE_YEARS * (base.ABASIC / 30) * base.ENTITLED_DAYS) > 10
               THEN
                   10
               ELSE
                   0
           END
               AS STAMP_AMT,
           ROUND (base.SERVICE_YEARS * (base.ABASIC / 30) * base.ENTITLED_DAYS)
           - CASE
                 WHEN ROUND (base.SERVICE_YEARS * (base.ABASIC / 30) * base.ENTITLED_DAYS) > 10
                 THEN
                     10
                 ELSE
                     0
             END
               AS PAYABLE_AMT,
           base.REMARKS
      FROM (SELECT ed.END_NO,
                   v.EMP_ID,
                   v.EMP_CODE,
                   v.DPT_ID,
                   v.DSG_ID,
                   v.EMP_F_NAME AS EMP_NAME,
                   v.DESIG_NAME,
                   v.SEC_NAME,
                   ed.ENDED_STATUS,
                   v.EMP_STATUS,
                   v.EMP_JOINING_DATE AS JOINING_DATE,
                   ed.ENDED_DATE AS LAST_WORKING_DAY,
                   FLOOR (MONTHS_BETWEEN (ed.ENDED_DATE, v.EMP_JOINING_DATE) / 12)
                       AS SERVICE_YEARS,
                   NVL (v.AGROSS, 0) AS AGROSS,
                   NVL (v.ABASIC, 0) AS ABASIC,
                   CASE
                       WHEN FLOOR (MONTHS_BETWEEN (ed.ENDED_DATE, v.EMP_JOINING_DATE) / 12) >= 10
                       THEN
                           30
                       WHEN FLOOR (MONTHS_BETWEEN (ed.ENDED_DATE, v.EMP_JOINING_DATE) / 12) >= 4
                       THEN
                           15
                       WHEN FLOOR (MONTHS_BETWEEN (ed.ENDED_DATE, v.EMP_JOINING_DATE) / 12) >= 1
                       THEN
                           7
                       ELSE
                           0
                   END
                       AS ENTITLED_DAYS,
                   ed.REMARKS
              FROM HRM.EMP_ENDED ed
                   INNER JOIN HRM.V_EMP_INFO v
                       ON v.EMP_ID = ed.EMP_ID
             WHERE     v.EMP_JOINING_DATE IS NOT NULL
                   AND ed.ENDED_DATE IS NOT NULL
                   AND ed.ENDED_DATE >= v.EMP_JOINING_DATE
                   AND NVL (v.ABASIC, 0) > 0
                   AND NOT EXISTS
                           (SELECT 1
                              FROM HRM.EMP_SERVICE_BENEFIT sb
                             WHERE sb.EMP_ID = v.EMP_ID
                               AND sb.RECORD_TYPE = 'FINAL')) base
     WHERE base.SERVICE_YEARS >= 1;
