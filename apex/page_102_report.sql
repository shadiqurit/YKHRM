/* ============================================================================
   apex/page_102_report.sql
   Standalone Oracle APEX Page 102 — PL/SQL Dynamic Content Report Source
   Service Benefit Sheet — Option 2 (Basic Salary × Completed Years;
   3 to 11 Months Service = 1 Month Basic Salary)

   Layout matches "Service Benefit Sheet - Option 2.pdf":
     SL | Card No | Name / Designation | Joining Date | Last Working Day |
     Service Length (Completed Years) | Gross Salary | Basic Salary |
     Total Service Benefit | Stamp | Payable Amount | Signature
   With TOTAL row summarizing Total Service Benefit, Stamp, and Payable Amount.

   Required Page 102 Items:
     :P102_RECORD_TYPE  ('FINAL', 'TEMP', or 'ELIGIBLE')
     :P102_DPT_ID       (Optional Section ID)
     :P102_FROM_DATE    (Optional Date, DD-MON-YYYY)
     :P102_TO_DATE      (Optional Date, DD-MON-YYYY)
     :P102_EMP_ID       (Optional Employee ID)
   ============================================================================ */

DECLARE
    c_company_name      CONSTANT VARCHAR2 (100) := 'Y. K. Knitwear Limited';

    v_from_date         DATE := TO_DATE (:P102_FROM_DATE, 'DD-MON-YYYY');
    v_to_date           DATE := TO_DATE (:P102_TO_DATE, 'DD-MON-YYYY');
    v_dpt_id            NUMBER := :P102_DPT_ID;
    v_emp_id            NUMBER := :P102_EMP_ID;
    v_mode              VARCHAR2 (20) := UPPER (NVL (:P102_RECORD_TYPE, 'FINAL'));

    v_period_label      VARCHAR2 (100);
    v_section_count     PLS_INTEGER := 0;
    v_sl                PLS_INTEGER;
    v_sec_total_ben     NUMBER;
    v_sec_total_stamp   NUMBER;
    v_sec_total_pay     NUMBER;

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
            htp.p ('  <div class="sb-temp-note">*** TEMPORARY / TEST CALCULATION (OPTION 2) — NOT FINAL SUBMITTED ***</div>');
        END IF;

        htp.p ('  <div class="sb-header">');
        htp.p ('    <div class="sb-company">' || htf.escape_sc (c_company_name) || '</div>');
        htp.p ('    <div class="sb-title">Service Benefit Sheet</div>');
        htp.p ('    <div class="sb-period">' || htf.escape_sc (v_period_label) || '</div>');
        htp.p ('  </div>');
        htp.p ('  <div class="sb-section-label">Section : ' || htf.escape_sc (NVL (p_sec_name, 'N/A')) || '</div>');

        htp.p (q'[
  <table class="sb-table">
    <thead>
      <tr>
        <th style="width:3.5%;">SL</th>
        <th style="width:7%;">Card No</th>
        <th style="width:15%;">Name<br/>Designation</th>
        <th style="width:9%;">Joining Date</th>
        <th style="width:9%;">Last Working<br/>Day</th>
        <th style="width:9%;">Service<br/>Length<br/>(Completed<br/>Years)</th>
        <th style="width:8.5%;">Gross Salary</th>
        <th style="width:8.5%;">Basic Salary</th>
        <th style="width:9%;">Total Service<br/>Benefit</th>
        <th style="width:4.5%;">Stamp</th>
        <th style="width:8.5%;">Payable<br/>Amount</th>
        <th class="sb-sig-cell" style="width:8.5%;">Signature</th>
      </tr>
    </thead>
    <tbody>
]');
    END open_section_sheet;

    PROCEDURE print_row (
        p_sl               IN NUMBER,
        p_emp_code         IN VARCHAR2,
        p_emp_name         IN VARCHAR2,
        p_desig_name       IN VARCHAR2,
        p_joining_date     IN DATE,
        p_lwd              IN DATE,
        p_service_months   IN NUMBER,
        p_service_years    IN NUMBER,
        p_agross           IN NUMBER,
        p_abasic           IN NUMBER,
        p_total_benefit    IN NUMBER,
        p_stamp_amt        IN NUMBER,
        p_payable_amt      IN NUMBER)
    IS
    BEGIN
        htp.p ('      <tr>');
        htp.p ('        <td class="sb-bold">' || p_sl || '</td>');
        htp.p ('        <td class="sb-bold">' || htf.escape_sc (p_emp_code) || '</td>');
        IF p_desig_name IS NOT NULL
        THEN
            htp.p ('        <td class="sb-name-cell">'
                   || '<div class="sb-name-top">' || htf.escape_sc (p_emp_name) || '</div>'
                   || '<div class="sb-desig-bot">' || htf.escape_sc (p_desig_name) || '</div>'
                   || '</td>');
        ELSE
            htp.p ('        <td class="sb-left">' || htf.escape_sc (p_emp_name) || '</td>');
        END IF;
        htp.p ('        <td>' || TO_CHAR (p_joining_date, 'DD-MON-YYYY') || '</td>');
        htp.p ('        <td>' || TO_CHAR (p_lwd, 'DD-MON-YYYY') || '</td>');
        htp.p ('        <td>'
               || CASE
                      WHEN p_service_years >= 1 THEN TO_CHAR (p_service_years)
                      ELSE '1<br/><span style="font-size:10px;">(' || p_service_months || ' Mon)</span>'
                  END
               || '</td>');
        htp.p ('        <td>' || TO_CHAR (p_agross, 'FM999,999,990') || '</td>');
        htp.p ('        <td>' || TO_CHAR (p_abasic, 'FM999,999,990') || '</td>');
        htp.p ('        <td class="sb-bold">' || TO_CHAR (p_total_benefit, 'FM999,999,990') || '</td>');
        htp.p ('        <td>' || TO_CHAR (p_stamp_amt, 'FM999,999,990') || '</td>');
        htp.p ('        <td class="sb-bold">' || TO_CHAR (p_payable_amt, 'FM999,999,990') || '</td>');
        htp.p ('        <td></td>');
        htp.p ('      </tr>');
    END print_row;

    PROCEDURE close_section_sheet (
        p_total_benefit   IN NUMBER,
        p_total_stamp     IN NUMBER,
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
        htp.p ('        <td>' || TO_CHAR (p_total_benefit, 'FM999,999,990') || '</td>');
        htp.p ('        <td>' || TO_CHAR (p_total_stamp, 'FM999,999,990') || '</td>');
        htp.p ('        <td>' || TO_CHAR (p_total_payable, 'FM999,999,990') || '</td>');
        htp.p ('        <td></td>');
        htp.p ('      </tr>');
        htp.p (q'[
    </tbody>
  </table>
  <div class="sb-footer">
    <div class="sb-sig-block"><div class="sb-sig-line">Prepared by</div></div>
    <div class="sb-sig-block"><div class="sb-sig-line">Checked by</div></div>
    <div class="sb-sig-block"><div class="sb-sig-line">Manager Accounts</div></div>
    <div class="sb-sig-block"><div class="sb-sig-line">Managing Director</div></div>
  </div>
</div>
]');
    END close_section_sheet;
BEGIN
    IF v_from_date IS NOT NULL AND v_to_date IS NOT NULL AND TRUNC (v_from_date) != TRUNC (v_to_date)
    THEN
        v_period_label :=
            'Period : ' || TO_CHAR (v_from_date, 'DD-MON-YYYY') || ' to ' || TO_CHAR (v_to_date, 'DD-MON-YYYY');
    ELSE
        v_period_label :=
            'Period : As on ' || TO_CHAR (COALESCE (v_to_date, v_from_date, SYSDATE), 'DD-MON-YYYY');
    END IF;

    /* ---- Editable CSS (modify styles freely here in APEX Page 102) ---- */
    htp.p (q'[
<style id="sb-report-style">
  .sb-toolbar { margin: 0 0 14px 0; display: flex; gap: 10px; align-items: center; }
  .sb-btn-print { background: #1d4ed8; color: #fff; border: none; padding: 7px 16px; font-size: 13px; font-weight: 600; border-radius: 4px; cursor: pointer; }
  .sb-btn-print:hover { background: #1e40af; }
  .sb-btn-preview { background: #0f766e; color: #fff; border: none; padding: 7px 16px; font-size: 13px; font-weight: 600; border-radius: 4px; cursor: pointer; }
  .sb-btn-preview:hover { background: #115e59; }
  .sb-badge-temp { background: #fef3c7; color: #92400e; border: 1px solid #f59e0b; padding: 4px 10px; font-size: 12px; font-weight: 700; border-radius: 4px; }
  .sb-temp-note { text-align: center; color: #b45309; font-size: 12px; font-weight: 700; margin-bottom: 6px; letter-spacing: 0.4px; }
  .sb-sheet { font-family: Arial, Helvetica, sans-serif; color: #000; background: #fff; padding: 14px 18px; margin-bottom: 24px; display: flex; flex-direction: column; min-height: 185mm; box-sizing: border-box; }
  .sb-sheet-break { page-break-before: always; break-before: page; }
  .sb-header { text-align: center; margin-bottom: 14px; line-height: 1.35; }
  .sb-company { font-size: 15px; font-weight: 700; }
  .sb-title { font-size: 14px; font-weight: 700; }
  .sb-period { font-size: 13px; font-weight: 700; }
  .sb-section-label { font-size: 13px; font-weight: 700; margin: 10px 0 8px 28px; }
  .sb-table { width: 100%; border-collapse: collapse; border: 1.5px solid #000; font-size: 12px; }
  .sb-table th, .sb-table td { border: 1px solid #000; padding: 6px 5px; vertical-align: middle; }
  .sb-table th { font-weight: 700; text-align: center; background: #fff; line-height: 1.25; }
  .sb-table td { text-align: center; height: 48px; }
  .sb-table td.sb-left { text-align: left; padding-left: 7px; }
  .sb-table td.sb-name-cell { text-align: left; padding: 0; vertical-align: middle; }
  .sb-name-top { padding: 5px 7px; border-bottom: 1px solid #000; line-height: 1.25; }
  .sb-desig-bot { padding: 5px 7px; line-height: 1.25; }
  .sb-table td.sb-bold { font-weight: 700; }
  .sb-table tr.sb-total-row td { border-top: 2px solid #000; font-weight: 700; height: 28px; }
  .sb-sig-cell { min-width: 95px; }
  .sb-footer { display: flex; justify-content: space-between; margin: auto 36px 8px 36px; padding-top: 44px; page-break-inside: avoid; break-inside: avoid; }
  .sb-sig-block { width: 150px; text-align: left; }
  .sb-sig-line { border-top: 1px solid #000; padding-top: 4px; font-size: 12px; font-weight: 700; }
  .sb-empty { padding: 28px; text-align: center; font-family: Arial, sans-serif; color: #555; border: 1px dashed #bbb; background: #fafafa; }
  @media print {
    @page { size: A4 landscape; margin: 10mm; }
    .no-print, .t-Header, .t-Body-nav, .t-Footer, .t-BreadcrumbRegion, .t-Region-header { display: none !important; }
    body, .t-Body-main, .t-Body-content, .t-Region-body { margin: 0 !important; padding: 0 !important; background: #fff !important; }
    .sb-sheet { padding: 0; margin: 0; min-height: 185mm; }
  }
</style>
]');

    /* ---- Print Preview & Print Script ---- */
    htp.p (q'[
<script>
  function sbOpenPrintPreview(autoPrint) {
    var area = document.getElementById("sb-print-area");
    var styleEl = document.getElementById("sb-report-style");
    if (!area) { window.print(); return; }
    var w = window.open("", "_blank", "width=1200,height=800");
    w.document.open();
    w.document.write("<!DOCTYPE html><html><head><meta charset=\"UTF-8\"><title>Service Benefit Sheet (Option 2) - Print Preview</title>");
    if (styleEl) { w.document.write("<style>" + styleEl.innerHTML + "</style>"); }
    w.document.write("<style>body{margin:16px;background:#e5e7eb;} .sb-sheet{box-shadow:0 2px 8px rgba(0,0,0,0.12);max-width:1120px;margin:0 auto 24px auto;} .sb-pv-bar{max-width:1120px;margin:0 auto 12px auto;display:flex;gap:8px;} @media print{body{margin:0;background:#fff;} .sb-sheet{box-shadow:none;max-width:none;margin:0;}}</style>");
    w.document.write("</head><body>");
    w.document.write("<div class=\"sb-pv-bar no-print\"><button type=\"button\" class=\"sb-btn-print\" onclick=\"window.print();\">Print Now</button><button type=\"button\" class=\"sb-btn-preview\" onclick=\"window.close();\">Close</button></div>");
    w.document.write(area.innerHTML);
    w.document.write("</body></html>");
    w.document.close();
    if (autoPrint) { w.focus(); setTimeout(function(){ w.print(); }, 250); }
  }
</script>
]');

    htp.p ('<div class="sb-toolbar no-print">');
    htp.p ('  <button type="button" class="sb-btn-preview" onclick="sbOpenPrintPreview(false);">Print Preview</button>');
    htp.p ('  <button type="button" class="sb-btn-print" onclick="sbOpenPrintPreview(true);">Print Service Benefit Sheet (Option 2)</button>');
    IF v_mode = 'TEMP'
    THEN
        htp.p ('  <span class="sb-badge-temp">TEMPORARY / TEST CALCULATION (OPTION 2)</span>');
    ELSIF v_mode = 'ELIGIBLE'
    THEN
        htp.p ('  <span class="sb-badge-temp">PREVIEW (Active Service Benefit Queue — Option 2, Not Yet Final Submitted)</span>');
    END IF;
    htp.p ('</div>');
    htp.p ('<div id="sb-print-area">');

    IF v_mode = 'ELIGIBLE'
    THEN
        FOR sec IN (
            SELECT DISTINCT DPT_ID, NVL (SEC_NAME, 'N/A') AS SEC_NAME
              FROM HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE
             WHERE (v_from_date IS NULL OR TRUNC (LAST_WORKING_DAY) >= TRUNC (v_from_date))
               AND (v_to_date IS NULL OR TRUNC (LAST_WORKING_DAY) <= TRUNC (v_to_date))
               AND (v_dpt_id IS NULL OR DPT_ID = v_dpt_id)
               AND (v_emp_id IS NULL OR EMP_ID = v_emp_id)
             ORDER BY NVL (SEC_NAME, 'N/A')
        )
        LOOP
            v_section_count   := v_section_count + 1;
            v_sl              := 0;
            v_sec_total_ben   := 0;
            v_sec_total_stamp := 0;
            v_sec_total_pay   := 0;

            open_section_sheet (sec.SEC_NAME, v_section_count = 1);

            FOR emp IN (
                SELECT EMP_CODE,
                       EMP_NAME,
                       DESIG_NAME,
                       JOINING_DATE,
                       LAST_WORKING_DAY,
                       SERVICE_MONTHS,
                       SERVICE_YEARS,
                       AGROSS,
                       ABASIC,
                       OPT2_TOTAL_BENEFIT,
                       OPT2_STAMP_AMT,
                       OPT2_PAYABLE_AMT
                  FROM HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE
                 WHERE NVL (DPT_ID, -1) = NVL (sec.DPT_ID, -1)
                   AND (v_from_date IS NULL OR TRUNC (LAST_WORKING_DAY) >= TRUNC (v_from_date))
                   AND (v_to_date IS NULL OR TRUNC (LAST_WORKING_DAY) <= TRUNC (v_to_date))
                   AND (v_emp_id IS NULL OR EMP_ID = v_emp_id)
                 ORDER BY LAST_WORKING_DAY ASC, EMP_CODE ASC
            )
            LOOP
                v_sl              := v_sl + 1;
                v_sec_total_ben   := v_sec_total_ben + emp.OPT2_TOTAL_BENEFIT;
                v_sec_total_stamp := v_sec_total_stamp + emp.OPT2_STAMP_AMT;
                v_sec_total_pay   := v_sec_total_pay + emp.OPT2_PAYABLE_AMT;

                print_row (
                    v_sl,
                    emp.EMP_CODE,
                    emp.EMP_NAME,
                    emp.DESIG_NAME,
                    emp.JOINING_DATE,
                    emp.LAST_WORKING_DAY,
                    emp.SERVICE_MONTHS,
                    emp.SERVICE_YEARS,
                    emp.AGROSS,
                    emp.ABASIC,
                    emp.OPT2_TOTAL_BENEFIT,
                    emp.OPT2_STAMP_AMT,
                    emp.OPT2_PAYABLE_AMT);
            END LOOP;

            close_section_sheet (v_sec_total_ben, v_sec_total_stamp, v_sec_total_pay);
        END LOOP;
    ELSE
        -- Renders FINAL (official final submitted) or TEMP (test calculations) using Option 2 amounts
        FOR sec IN (
            SELECT DISTINCT DPT_ID, NVL (SEC_NAME, 'N/A') AS SEC_NAME
              FROM HRM.V_EMP_SERVICE_BENEFIT
             WHERE RECORD_TYPE = v_mode
               AND (v_from_date IS NULL OR TRUNC (LAST_WORKING_DAY) >= TRUNC (v_from_date))
               AND (v_to_date IS NULL OR TRUNC (LAST_WORKING_DAY) <= TRUNC (v_to_date))
               AND (v_dpt_id IS NULL OR DPT_ID = v_dpt_id)
               AND (v_emp_id IS NULL OR EMP_ID = v_emp_id)
             ORDER BY NVL (SEC_NAME, 'N/A')
        )
        LOOP
            v_section_count   := v_section_count + 1;
            v_sl              := 0;
            v_sec_total_ben   := 0;
            v_sec_total_stamp := 0;
            v_sec_total_pay   := 0;

            open_section_sheet (sec.SEC_NAME, v_section_count = 1);

            FOR emp IN (
                SELECT EMP_CODE,
                       EMP_NAME,
                       DESIG_NAME,
                       JOINING_DATE,
                       LAST_WORKING_DAY,
                       SERVICE_MONTHS,
                       SERVICE_YEARS,
                       AGROSS,
                       ABASIC,
                       OPT2_TOTAL_BENEFIT,
                       OPT2_STAMP_AMT,
                       OPT2_PAYABLE_AMT
                  FROM HRM.V_EMP_SERVICE_BENEFIT
                 WHERE RECORD_TYPE = v_mode
                   AND NVL (DPT_ID, -1) = NVL (sec.DPT_ID, -1)
                   AND (v_from_date IS NULL OR TRUNC (LAST_WORKING_DAY) >= TRUNC (v_from_date))
                   AND (v_to_date IS NULL OR TRUNC (LAST_WORKING_DAY) <= TRUNC (v_to_date))
                   AND (v_emp_id IS NULL OR EMP_ID = v_emp_id)
                 ORDER BY LAST_WORKING_DAY ASC, EMP_CODE ASC
            )
            LOOP
                v_sl              := v_sl + 1;
                v_sec_total_ben   := v_sec_total_ben + emp.OPT2_TOTAL_BENEFIT;
                v_sec_total_stamp := v_sec_total_stamp + emp.OPT2_STAMP_AMT;
                v_sec_total_pay   := v_sec_total_pay + emp.OPT2_PAYABLE_AMT;

                print_row (
                    v_sl,
                    emp.EMP_CODE,
                    emp.EMP_NAME,
                    emp.DESIG_NAME,
                    emp.JOINING_DATE,
                    emp.LAST_WORKING_DAY,
                    emp.SERVICE_MONTHS,
                    emp.SERVICE_YEARS,
                    emp.AGROSS,
                    emp.ABASIC,
                    emp.OPT2_TOTAL_BENEFIT,
                    emp.OPT2_STAMP_AMT,
                    emp.OPT2_PAYABLE_AMT);
            END LOOP;

            close_section_sheet (v_sec_total_ben, v_sec_total_stamp, v_sec_total_pay);
        END LOOP;
    END IF;

    IF v_section_count = 0
    THEN
        htp.p ('<div class="sb-empty">No service benefit records found for the selected date range and filters.</div>');
    END IF;

    htp.p ('</div>');
END;
