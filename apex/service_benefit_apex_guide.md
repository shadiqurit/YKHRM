# Oracle APEX Setup Guide — Service Benefit Process (TEMP / FINAL) & Date-Wise PL/SQL Dynamic Content Report

## 1. Deploy Database Objects (Run in Order in `HRM` Schema)

1. `sql/01_EMP_SERVICE_BENEFIT.sql` — Creates `HRM.EMP_SERVICE_BENEFIT`, unique index on `FINAL` per `EMP_ID`, sequence, PK trigger, and **protection trigger** `TRG_EMP_SB_PROTECT_FINAL` (blocks deleting or altering any `FINAL` submitted record).
2. `sql/02_V_EMP_SERVICE_BENEFIT.sql` — Creates `HRM.V_EMP_SERVICE_BENEFIT` and `HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE`.
3. `sql/03_PKG_SERVICE_BENEFIT.sql` — Creates `HRM.PKG_SERVICE_BENEFIT`.

---

## 2. APEX Page 1 — Service Benefit Process & Tracking (Page `100`)

### Filter & Parameter Items
- `P100_TEMP_DATE` — Date Picker (`Temporary Last Date`, **no default / optional**):
  - **When filled**: Temporary calculation runs **ONLY for Active employees** (not in `EMP_ENDED`).
  - **When left blank**: Calculation runs **ONLY for Inactive / Ended employees** (in `EMP_ENDED`).
- `P100_DPT_ID` — Select List (`Section`):
  ```sql
  SELECT SEC_NAME d, SEC_ID r
    FROM HRM.PR_SECTION
   ORDER BY SEC_NAME
  ```
- `P100_ENDED_STATUS` — Select List (`Ended Status`, optional):
  ```sql
  SELECT DISTINCT ENDED_STATUS d, ENDED_STATUS r
    FROM HRM.EMP_ENDED
   WHERE ENDED_STATUS IS NOT NULL
   ORDER BY ENDED_STATUS
  ```
- `P100_EMP_ID` — Popup LOV (`Employee`, optional — includes active & ended employees so TEMP calculation works for anyone):
  ```sql
  SELECT EMP_CODE || ' - ' || EMP_F_NAME d, EMP_ID r
    FROM HRM.V_EMP_INFO
   ORDER BY EMP_CODE
  ```
- `P100_ACTION_SB_ID` — Hidden item (for row-level Final Submit / Delete Temp / Mark Paid actions).

### Button 1: `BTN_TEMP_CALC` ("Temporary Calculation (Test)")
- If `P100_TEMP_DATE` is entered → calculates **ONLY Active employees** (not in `EMP_ENDED`) using `P100_TEMP_DATE`.
- If `P100_TEMP_DATE` is blank → calculates **ONLY Inactive / Ended employees** (in `EMP_ENDED`) using their real `ENDED_DATE`.
- Active employees can **never** be Final Submitted.
```plsql
DECLARE
    v_processed   NUMBER;
    v_skipped     NUMBER;
BEGIN
    HRM.PKG_SERVICE_BENEFIT.process_temp (
        p_calc_date     => TO_DATE (:P100_TEMP_DATE, 'DD-MON-YYYY'),
        p_dpt_id        => :P100_DPT_ID,
        p_ended_status  => :P100_ENDED_STATUS,
        p_emp_id        => :P100_EMP_ID,
        p_user          => :APP_USER,
        p_processed_cnt => v_processed,
        p_skipped_cnt   => v_skipped);

    apex_application.g_print_success_message :=
        'Temporary calculation completed: ' || v_processed || ' calculated, ' || v_skipped || ' skipped.';
END;
```

### Button 2: `BTN_FINAL_SUBMIT` ("Final Submit (Ended / Terminated Only)")
Strictly processes ONLY employees present in `HRM.EMP_ENDED`. Once Final Submitted, records are **permanently locked and cannot be deleted**.
```plsql
DECLARE
    v_processed   NUMBER;
    v_skipped     NUMBER;
BEGIN
    HRM.PKG_SERVICE_BENEFIT.process_final (
        p_dpt_id        => :P100_DPT_ID,
        p_ended_status  => :P100_ENDED_STATUS,
        p_emp_id        => :P100_EMP_ID,
        p_user          => :APP_USER,
        p_processed_cnt => v_processed,
        p_skipped_cnt   => v_skipped);

    apex_application.g_print_success_message :=
        'Final Service Benefit submitted: ' || v_processed || ' finalized, ' || v_skipped || ' skipped.';
END;
```

### Button 3: `BTN_CLEAR_TEMP` ("Clear Temporary Calculations")
```plsql
BEGIN
    HRM.PKG_SERVICE_BENEFIT.clear_all_temp (
        p_dpt_id => :P100_DPT_ID,
        p_user   => :APP_USER);

    apex_application.g_print_success_message := 'Temporary calculations cleared (Final records untouched).';
END;
```

### Region A — Ended / Terminated Employees Waiting for Final Submit (Interactive Report)
```sql
SELECT END_NO,
       EMP_CODE,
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
       PAYABLE_AMT
  FROM HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE
 WHERE (:P100_DPT_ID       IS NULL OR DPT_ID = :P100_DPT_ID)
   AND (:P100_ENDED_STATUS IS NULL OR ENDED_STATUS = :P100_ENDED_STATUS)
   AND (:P100_EMP_ID       IS NULL OR EMP_ID = :P100_EMP_ID)
 ORDER BY LAST_WORKING_DAY DESC, SEC_NAME, EMP_CODE
```

### Region B — Processed Records (`TEMP` & `FINAL` Interactive Report)
Include an `ACTIONS` column (set its column attribute **Escape special characters = Off** in APEX):
```sql
SELECT SB_ID,
       RECORD_TYPE,
       BENEFIT_STATUS,
       IS_ENDED,
       EMP_CODE,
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
       PROCESS_DATE,
       PROCESSED_BY,
       FINALIZED_DATE,
       FINALIZED_BY,
       PAID_DATE,
       PAID_BY,
       REMARKS,
       CASE
           WHEN RECORD_TYPE = 'TEMP' AND IS_ENDED = 'Y' THEN
               '<button type="button" class="t-Button t-Button--tiny t-Button--success" '
               || 'onclick="apex.confirm(''Final submit? Cannot delete later.'', {request:''FINALIZE_ROW'', set:{''P100_ACTION_SB_ID'':''' || SB_ID || '''}});">Final Submit</button> '
               || '<button type="button" class="t-Button t-Button--tiny t-Button--danger" '
               || 'onclick="apex.confirm(''Delete this temp row?'', {request:''DELETE_ROW'', set:{''P100_ACTION_SB_ID'':''' || SB_ID || '''}});">Delete</button>'
           WHEN RECORD_TYPE = 'TEMP' AND IS_ENDED = 'N' THEN
               '<button type="button" class="t-Button t-Button--tiny t-Button--danger" '
               || 'onclick="apex.confirm(''Delete this temp row?'', {request:''DELETE_ROW'', set:{''P100_ACTION_SB_ID'':''' || SB_ID || '''}});">Delete</button>'
           WHEN RECORD_TYPE = 'FINAL' AND BENEFIT_STATUS = 'FINAL' THEN
               '<button type="button" class="t-Button t-Button--tiny t-Button--hot" '
               || 'onclick="apex.confirm(''Mark this record as PAID?'', {request:''MARK_PAID_ROW'', set:{''P100_ACTION_SB_ID'':''' || SB_ID || '''}});">Mark Paid</button>'
           ELSE
               '<span class="u-success-text">Paid</span>'
       END AS ACTIONS
  FROM HRM.V_EMP_SERVICE_BENEFIT
 WHERE (:P100_DPT_ID       IS NULL OR DPT_ID = :P100_DPT_ID)
   AND (:P100_ENDED_STATUS IS NULL OR ENDED_STATUS = :P100_ENDED_STATUS)
   AND (:P100_EMP_ID       IS NULL OR EMP_ID = :P100_EMP_ID)
 ORDER BY RECORD_TYPE DESC, LAST_WORKING_DAY DESC, SEC_NAME, EMP_CODE
```

### Row-Level Workflow Processes (Processing Tab → Create 3 PL/SQL Processes)
Set **Value Protected = Off** on hidden item `P100_ACTION_SB_ID`, then create 3 Page Processes with Server-side Condition **Request = Value**:

1. **Process Name:** `Finalize Row` | **Condition:** Request = `FINALIZE_ROW`
```plsql
BEGIN
    HRM.PKG_SERVICE_BENEFIT.finalize_temp (
        p_sb_id => :P100_ACTION_SB_ID,
        p_user  => :APP_USER);
    apex_application.g_print_success_message := 'Record final submitted and locked.';
END;
```

2. **Process Name:** `Delete Temp Row` | **Condition:** Request = `DELETE_ROW`
```plsql
BEGIN
    HRM.PKG_SERVICE_BENEFIT.delete_temp (
        p_sb_id => :P100_ACTION_SB_ID);
    apex_application.g_print_success_message := 'Temporary record deleted.';
END;
```

3. **Process Name:** `Mark Paid Row` | **Condition:** Request = `MARK_PAID_ROW`
```plsql
BEGIN
    HRM.PKG_SERVICE_BENEFIT.mark_paid (
        p_sb_id => :P100_ACTION_SB_ID,
        p_user  => :APP_USER);
    apex_application.g_print_success_message := 'Record marked as PAID.';
END;
```

---

## 3. APEX Page 2 — Date-Wise Service Benefit Sheet (PL/SQL Dynamic Content, Page `101`)

### Filter Region Items (give the filter region CSS class `no-print`)
- `P101_RECORD_TYPE` — Select List (`Report Type`, default `FINAL`, Display Null = `No`):
  - `Final Report (Final Submitted)` → `FINAL`
  - `Temporary Report (All Temporary)` → `TEMP`
  - `Ended / Terminated (Not Finalized)` → `ELIGIBLE`
- `P101_DPT_ID` — Select List (`Section`, Display Null = `Yes`, Null Display Value = `- All Sections -`):
  ```sql
  SELECT SEC_NAME d, SEC_ID r
    FROM HRM.PR_SECTION
   ORDER BY SEC_NAME
  ```
- `P101_FROM_DATE` — Date Picker (`From Date`, optional — leave blank to show all dates)
- `P101_TO_DATE` — Date Picker (`To Date`, optional — leave blank to show all dates)
- `P101_EMP_ID` — Popup LOV (`Employee`, optional)

### Region: Date-Wise Service Benefit Sheet
- **Region Type:** `PL/SQL Dynamic Content` (Classic)
- **PL/SQL Source:**
```plsql
BEGIN
    HRM.PKG_SERVICE_BENEFIT.render_report (
        p_from_date   => TO_DATE (:P101_FROM_DATE, 'DD-MON-YYYY'),
        p_to_date     => TO_DATE (:P101_TO_DATE,   'DD-MON-YYYY'),
        p_dpt_id      => :P101_DPT_ID,
        p_emp_id      => :P101_EMP_ID,
        p_record_type => NVL (:P101_RECORD_TYPE, 'FINAL'));
END;
```

> **Note:** When both `P101_FROM_DATE` and `P101_TO_DATE` are entered, the report header automatically shows `Period : DD/MM/YYYY to DD/MM/YYYY` and orders rows date-wise (`LAST_WORKING_DAY ASC, EMP_CODE ASC`) within each section.
