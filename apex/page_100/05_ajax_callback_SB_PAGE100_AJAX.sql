/* ============================================================================
   apex/page_100/05_ajax_callback_SB_PAGE100_AJAX.sql
   Oracle APEX Page 100 -> Processing -> Ajax Callback (Name: SB_PAGE100_AJAX)
   Supports Option 1 (Page 101), Option 2 (Page 102) & Notice Pay (Page 103).
   ============================================================================ */
DECLARE
  v_act     VARCHAR2(50)  := UPPER(TRIM(apex_application.g_x01));
  v_user    VARCHAR2(200) := COALESCE(:APP_USER, USER);
  v_started BOOLEAN       := FALSE;

  FUNCTION n(p VARCHAR2) RETURN NUMBER IS
  BEGIN RETURN CASE WHEN TRIM(p) IS NOT NULL THEN TO_NUMBER(TRIM(p)) END; END;

  FUNCTION dt(p VARCHAR2, d DATE DEFAULT NULL) RETURN DATE IS
    v VARCHAR2(30) := UPPER(TRIM(p));
  BEGIN
    IF v IS NULL THEN RETURN d; END IF;
    IF REGEXP_LIKE(v, '^\d{4}-\d{2}-\d{2}$') THEN
      RETURN TO_DATE(v, 'YYYY-MM-DD');
    END IF;
    RETURN TO_DATE(v, 'DD-MON-YYYY');
  END;

  PROCEDURE ok_msg(p_msg VARCHAR2) IS
  BEGIN
    v_started := TRUE;
    apex_json.open_object;
    apex_json.write('status', 'OK');
    apex_json.write('message', p_msg);
    apex_json.close_object;
  END;

  PROCEDURE p_dashboard IS
    v_dpt NUMBER := n(apex_application.g_x02);
    v_emp NUMBER := n(apex_application.g_x03);
    v_dsg NUMBER := n(apex_application.g_x04);
    v_pq NUMBER := 0; v_tc NUMBER := 0; v_fc NUMBER := 0; v_pc NUMBER := 0;
    v_pay NUMBER := 0; v_pay2 NUMBER := 0; v_payn NUMBER := 0;
  BEGIN
    SELECT COUNT(1) INTO v_pq FROM HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE
     WHERE (v_dpt IS NULL OR DPT_ID = v_dpt)
       AND (v_emp IS NULL OR EMP_ID = v_emp)
       AND (v_dsg IS NULL OR DSG_ID = v_dsg);

    SELECT NVL(SUM(CASE WHEN RECORD_TYPE='TEMP' THEN 1 ELSE 0 END),0),
           NVL(SUM(CASE WHEN RECORD_TYPE='FINAL' AND BENEFIT_STATUS='FINAL' THEN 1 ELSE 0 END),0),
           NVL(SUM(CASE WHEN RECORD_TYPE='FINAL' AND BENEFIT_STATUS='PAID' THEN 1 ELSE 0 END),0),
           NVL(SUM(CASE WHEN RECORD_TYPE='FINAL' THEN PAYABLE_AMT ELSE 0 END),0),
           NVL(SUM(CASE WHEN RECORD_TYPE='FINAL' THEN OPT2_PAYABLE_AMT ELSE 0 END),0),
           NVL(SUM(CASE WHEN RECORD_TYPE='FINAL' THEN NOTICE_NET_PAY ELSE 0 END),0)
      INTO v_tc, v_fc, v_pc, v_pay, v_pay2, v_payn
      FROM HRM.EMP_SERVICE_BENEFIT
     WHERE (v_dpt IS NULL OR DPT_ID = v_dpt)
       AND (v_emp IS NULL OR EMP_ID = v_emp)
       AND (v_dsg IS NULL OR DSG_ID = v_dsg);

    v_started := TRUE;
    apex_json.open_object;
    apex_json.write('status', 'OK');
    apex_json.open_object('kpi');
    apex_json.write('pendingQueue', v_pq);
    apex_json.write('tempCount', v_tc);
    apex_json.write('finalCount', v_fc);
    apex_json.write('paidCount', v_pc);
    apex_json.write('totalPayableFinal', v_pay);
    apex_json.write('totalPayableFinalOpt2', v_pay2);
    apex_json.write('totalPayableFinalNotice', v_payn);
    apex_json.close_object;
    apex_json.close_object;
  END;

  PROCEDURE p_emp_lov IS
    v_dpt NUMBER := n(apex_application.g_x02);
    v_dsg NUMBER := n(apex_application.g_x03);
  BEGIN
    v_started := TRUE;
    apex_json.open_object; apex_json.write('status', 'OK');

    apex_json.open_array('designations');
    FOR d IN (
      SELECT v.DSG_ID, NVL(v.DESIG_NAME, 'Designation #' || v.DSG_ID) DESIG_NAME, COUNT(1) ACTIVE_CNT
        FROM HRM.V_EMP_INFO v
       WHERE NVL(v.EMP_STATUS,'I') = 'A'
         AND v.DSG_ID IS NOT NULL
         AND NOT EXISTS (SELECT 1 FROM HRM.EMP_ENDED ed WHERE ed.EMP_ID = v.EMP_ID)
         AND (v_dpt IS NULL OR v.DPT_ID = v_dpt)
       GROUP BY v.DSG_ID, NVL(v.DESIG_NAME, 'Designation #' || v.DSG_ID)
       ORDER BY NVL(v.DESIG_NAME, 'Designation #' || v.DSG_ID)
    ) LOOP
      apex_json.open_object;
      apex_json.write('dsgId', d.DSG_ID);
      apex_json.write('desigName', d.DESIG_NAME);
      apex_json.write('activeCnt', d.ACTIVE_CNT);
      apex_json.close_object;
    END LOOP;
    apex_json.close_array;

    apex_json.open_array('employees');
    FOR r IN (
      SELECT v.EMP_ID, v.EMP_CODE, v.EMP_F_NAME EMP_NAME, v.DESIG_NAME, v.SEC_NAME
        FROM HRM.V_EMP_INFO v
       WHERE NVL(v.EMP_STATUS,'I') = 'A'
         AND NOT EXISTS (SELECT 1 FROM HRM.EMP_ENDED ed WHERE ed.EMP_ID = v.EMP_ID)
         AND (v_dpt IS NULL OR v.DPT_ID = v_dpt)
         AND (v_dsg IS NULL OR v.DSG_ID = v_dsg)
       ORDER BY v.EMP_CODE
    ) LOOP
      apex_json.open_object;
      apex_json.write('empId', r.EMP_ID); apex_json.write('empCode', r.EMP_CODE);
      apex_json.write('empName', r.EMP_NAME); apex_json.write('desigName', r.DESIG_NAME);
      apex_json.write('secName', r.SEC_NAME);
      apex_json.close_object;
    END LOOP;
    apex_json.close_array; apex_json.close_object;
  END;

  PROCEDURE p_active_employees IS
    v_dpt NUMBER := n(apex_application.g_x02);
    v_emp NUMBER := n(apex_application.g_x03);
    v_lwd DATE   := dt(apex_application.g_x04, TRUNC(SYSDATE));
    v_dsg NUMBER := n(apex_application.g_x05);
    v_elwd DATE; v_mo NUMBER; v_yr NUMBER; v_dy NUMBER;
    v_tb NUMBER; v_st NUMBER; v_py NUMBER;
    v_tb2 NUMBER; v_st2 NUMBER; v_py2 NUMBER;
    v_nm NUMBER := HRM.PKG_SERVICE_BENEFIT.c_notice_pay_months;
    v_nt NUMBER; v_ns NUMBER; v_nn NUMBER;
    v_cs VARCHAR2(30); v_cr VARCHAR2(100);
  BEGIN
    v_started := TRUE;
    apex_json.open_object; apex_json.write('status', 'OK'); apex_json.open_array('rows');
    FOR r IN (
      SELECT v.EMP_ID, v.EMP_CODE, v.EMP_F_NAME EMP_NAME, v.DESIG_NAME, v.SEC_NAME,
             v.EMP_JOINING_DATE JDT,
             NVL(UPPER(TRIM(prd.TYPE)),'F') DEPT_TYPE,
             CASE WHEN UPPER(TRIM(NVL(prd.TYPE,'F'))) = 'P' THEN HRM.PKG_SERVICE_BENEFIT.c_prod_salary ELSE NVL(v.AGROSS,0) END AGROSS,
             CASE WHEN UPPER(TRIM(NVL(prd.TYPE,'F'))) = 'P' THEN HRM.PKG_SERVICE_BENEFIT.c_prod_salary ELSE NVL(v.ABASIC,0) END ABASIC,
             sbe.SB_EMP_ID, sbe.STATUS QST, sbe.LAST_WORKING_DAY QLWD, sbe.REMARKS QREM,
             (SELECT COUNT(1) FROM HRM.EMP_SERVICE_BENEFIT sb WHERE sb.EMP_ID = v.EMP_ID AND sb.RECORD_TYPE='FINAL') FCNT
        FROM HRM.V_EMP_INFO v
        INNER JOIN HRM.PR_EMPLOYEE_LIST pel ON pel.EMP_ID = v.EMP_ID
        LEFT JOIN HRM.PR_DEPARTMENT prd ON prd.DPT_ID = pel.SEC_ID
        LEFT JOIN HRM.EMP_SB_EMPLOYEE sbe ON sbe.EMP_ID = v.EMP_ID AND sbe.STATUS != 'CANCELLED'
       WHERE NVL(v.EMP_STATUS,'I') = 'A'
         AND NOT EXISTS (SELECT 1 FROM HRM.EMP_ENDED ed WHERE ed.EMP_ID = v.EMP_ID)
         AND (v_dpt IS NULL OR v.DPT_ID = v_dpt)
         AND (v_dsg IS NULL OR v.DSG_ID = v_dsg)
         AND (v_emp IS NULL OR v.EMP_ID = v_emp)
       ORDER BY v.SEC_NAME, v.EMP_CODE
    ) LOOP
      v_elwd := NVL(r.QLWD, v_lwd);
      v_mo   := HRM.PKG_SERVICE_BENEFIT.get_service_months(r.JDT, v_elwd);
      v_yr   := FLOOR(v_mo / 12);
      v_dy   := HRM.PKG_SERVICE_BENEFIT.get_entitled_days(v_yr, v_mo);
      IF r.JDT IS NOT NULL AND TRUNC(v_elwd) >= TRUNC(r.JDT) AND r.ABASIC > 0 THEN
        v_nt := HRM.PKG_SERVICE_BENEFIT.calc_notice_pay(r.ABASIC, v_nm);
        v_ns := CASE WHEN v_nt > 10 THEN 10 ELSE 0 END;
        v_nn := v_nt - v_ns;
      ELSE
        v_nt := 0; v_ns := 0; v_nn := 0;
      END IF;

      IF v_mo >= 3 AND r.ABASIC > 0 THEN
        v_tb  := HRM.PKG_SERVICE_BENEFIT.calc_option1_benefit(v_yr, v_mo, r.ABASIC);
        v_st  := CASE WHEN v_tb > 10 THEN 10 ELSE 0 END;
        v_py  := v_tb - v_st;
        v_tb2 := HRM.PKG_SERVICE_BENEFIT.calc_option2_benefit(v_yr, v_mo, r.ABASIC);
        v_st2 := CASE WHEN v_tb2 > 10 THEN 10 ELSE 0 END;
        v_py2 := v_tb2 - v_st2;
      ELSE
        v_tb := 0; v_st := 0; v_py := 0;
        v_tb2 := 0; v_st2 := 0; v_py2 := 0;
      END IF;

      IF r.FCNT > 0 THEN v_cs := 'FINALIZED'; v_cr := 'Already Finalized';
      ELSIF r.SB_EMP_ID IS NOT NULL THEN v_cs := 'IN_QUEUE'; v_cr := 'In Queue (' || r.QST || ')';
      ELSIF r.JDT IS NULL THEN v_cs := 'INELIGIBLE'; v_cr := 'No Joining Date';
      ELSIF TRUNC(v_elwd) < TRUNC(r.JDT) THEN v_cs := 'INELIGIBLE'; v_cr := 'LWD < Joining Date';
      ELSIF r.ABASIC <= 0 THEN v_cs := 'INELIGIBLE'; v_cr := 'Basic Salary = 0';
      ELSIF v_mo < 3 THEN v_cs := 'NOTICE_ONLY'; v_cr := 'Notice Pay Only (< 3 Mon)';
      ELSIF v_yr = 0 THEN v_cs := 'ELIGIBLE'; v_cr := 'Eligible (3-11 Mon)';
      ELSE v_cs := 'ELIGIBLE'; v_cr := 'Eligible (Active)'; END IF;

      apex_json.open_object;
      apex_json.write('empId', r.EMP_ID); apex_json.write('empCode', r.EMP_CODE);
      apex_json.write('empName', r.EMP_NAME); apex_json.write('desigName', r.DESIG_NAME);
      apex_json.write('secName', r.SEC_NAME);
      apex_json.write('joiningDateIso', TO_CHAR(r.JDT,'YYYY-MM-DD'));
      apex_json.write('joiningDateDisp', TO_CHAR(r.JDT,'DD-MON-YYYY'));
      apex_json.write('lwdIso', TO_CHAR(v_elwd,'YYYY-MM-DD'));
      apex_json.write('lwdDisp', TO_CHAR(v_elwd,'DD-MON-YYYY'));
      apex_json.write('agross', r.AGROSS); apex_json.write('abasic', r.ABASIC);
      apex_json.write('deptType', r.DEPT_TYPE);
      apex_json.write('serviceMonths', v_mo); apex_json.write('serviceYears', v_yr);
      apex_json.write('entitledDays', v_dy);
      apex_json.write('totalBenefit', v_tb); apex_json.write('stampAmt', v_st); apex_json.write('payableAmt', v_py);
      apex_json.write('opt2TotalBenefit', v_tb2); apex_json.write('opt2StampAmt', v_st2); apex_json.write('opt2PayableAmt', v_py2);
      apex_json.write('noticePayMonths', v_nm); apex_json.write('noticeTotalSalary', v_nt); apex_json.write('noticeStampAmt', v_ns); apex_json.write('noticeNetPay', v_nn);
      apex_json.write('sbEmpId', r.SB_EMP_ID); apex_json.write('queueStatus', r.QST);
      apex_json.write('finalCnt', r.FCNT); apex_json.write('checkState', v_cs);
      apex_json.write('checkReason', v_cr); apex_json.write('remarks', r.QREM);
      apex_json.close_object;
    END LOOP;
    apex_json.close_array; apex_json.close_object;
  END;

  PROCEDURE p_save_queue IS
    TYPE t_num IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    TYPE t_str IS TABLE OF VARCHAR2(400) INDEX BY PLS_INTEGER;
    v_ids t_num; v_errs t_str;
    v_sv PLS_INTEGER := 0; v_sk PLS_INTEGER := 0; v_ec PLS_INTEGER := 0;
    v_eid NUMBER; v_lwd DATE; v_sep VARCHAR2(10); v_rem VARCHAR2(500);
    v_code VARCHAR2(50); v_st CHAR(1); v_jdt DATE; v_bas NUMBER; v_c NUMBER;
    PROCEDURE add_err(p_m VARCHAR2) IS BEGIN v_sk := v_sk + 1; v_ec := v_ec + 1; v_errs(v_ec) := p_m; END;
  BEGIN
    FOR i IN 1 .. apex_application.g_f01.COUNT LOOP
      BEGIN
        v_eid := n(apex_application.g_f01(i));
        v_lwd := dt(CASE WHEN apex_application.g_f02.EXISTS(i) THEN apex_application.g_f02(i) END, TRUNC(SYSDATE));
        v_sep := CASE WHEN apex_application.g_f03.EXISTS(i) THEN SUBSTR(TRIM(apex_application.g_f03(i)),1,1) END;
        v_rem := CASE WHEN apex_application.g_f04.EXISTS(i) THEN SUBSTR(TRIM(apex_application.g_f04(i)),1,500) END;

        BEGIN
          SELECT v.EMP_CODE, v.EMP_STATUS, v.EMP_JOINING_DATE,
                 CASE WHEN UPPER(TRIM(NVL(prd.TYPE,'F'))) = 'P' THEN HRM.PKG_SERVICE_BENEFIT.c_prod_salary ELSE NVL(v.ABASIC,0) END
            INTO v_code, v_st, v_jdt, v_bas
            FROM HRM.V_EMP_INFO v
            INNER JOIN HRM.PR_EMPLOYEE_LIST pel ON pel.EMP_ID = v.EMP_ID
            LEFT JOIN HRM.PR_DEPARTMENT prd ON prd.DPT_ID = pel.SEC_ID
           WHERE v.EMP_ID = v_eid;
        EXCEPTION WHEN NO_DATA_FOUND THEN add_err('EMP_ID '||v_eid||': Not found.'); CONTINUE; END;

        IF NVL(v_st,'I') != 'A' THEN add_err(v_code||': Not active.'); CONTINUE; END IF;
        SELECT COUNT(1) INTO v_c FROM HRM.EMP_ENDED WHERE EMP_ID = v_eid;
        IF v_c > 0 THEN add_err(v_code||': Already in EMP_ENDED.'); CONTINUE; END IF;
        SELECT COUNT(1) INTO v_c FROM HRM.EMP_SERVICE_BENEFIT WHERE EMP_ID = v_eid AND RECORD_TYPE='FINAL';
        IF v_c > 0 THEN add_err(v_code||': Already finalized.'); CONTINUE; END IF;
        SELECT COUNT(1) INTO v_c FROM HRM.EMP_SB_EMPLOYEE WHERE EMP_ID = v_eid AND STATUS != 'CANCELLED';
        IF v_c > 0 THEN add_err(v_code||': Already in Queue.'); CONTINUE; END IF;
        IF v_jdt IS NULL OR TRUNC(v_lwd) < TRUNC(v_jdt) THEN add_err(v_code||': Invalid LWD/Joining Date.'); CONTINUE; END IF;
        IF v_bas <= 0 THEN add_err(v_code||': Basic Salary = 0.'); CONTINUE; END IF;

        INSERT INTO HRM.EMP_SB_EMPLOYEE (EMP_ID, EMP_CODE, LAST_WORKING_DAY, ENDED_STATUS, STATUS, REMARKS, CREATED_DATE, CREATED_BY)
        VALUES (v_eid, v_code, v_lwd, v_sep, 'PENDING', v_rem, SYSDATE, v_user);
        v_sv := v_sv + 1; v_ids(v_sv) := v_eid;
      EXCEPTION WHEN OTHERS THEN add_err('EMP_ID '||v_eid||': '||SUBSTR(SQLERRM,1,200)); END;
    END LOOP;
    COMMIT;

    v_started := TRUE;
    apex_json.open_object;
    apex_json.write('status', CASE WHEN v_sv > 0 THEN 'OK' ELSE 'WARNING' END);
    apex_json.write('savedCount', v_sv); apex_json.write('skippedCount', v_sk);
    apex_json.open_array('savedIds'); FOR j IN 1 .. v_sv LOOP apex_json.write(v_ids(j)); END LOOP; apex_json.close_array;
    apex_json.open_array('errors');   FOR k IN 1 .. v_ec LOOP apex_json.write(v_errs(k)); END LOOP; apex_json.close_array;
    apex_json.close_object;
  END;

  PROCEDURE p_load_queue IS
    v_dpt NUMBER := n(apex_application.g_x02);
    v_emp NUMBER := n(apex_application.g_x03);
    v_flt VARCHAR2(30) := UPPER(NVL(TRIM(apex_application.g_x04), 'ACTIVE_QUEUE'));
    v_dsg NUMBER := n(apex_application.g_x05);
    v_mo NUMBER; v_yr NUMBER; v_dy NUMBER; v_tb NUMBER; v_py NUMBER; v_tb2 NUMBER; v_py2 NUMBER;
    v_nt NUMBER; v_nn NUMBER;
  BEGIN
    v_started := TRUE;
    apex_json.open_object; apex_json.write('status', 'OK'); apex_json.open_array('rows');
    FOR r IN (
      SELECT sbe.SB_EMP_ID, sbe.EMP_ID, v.EMP_CODE, v.EMP_F_NAME EMP_NAME, v.DESIG_NAME, v.SEC_NAME,
             NVL(v.EMP_STATUS,'I') EMP_STATUS, v.EMP_JOINING_DATE JDT, sbe.LAST_WORKING_DAY LWD,
             sbe.ENDED_STATUS, sbe.STATUS QST,
             NVL(UPPER(TRIM(prd.TYPE)),'F') DEPT_TYPE,
             CASE WHEN UPPER(TRIM(NVL(prd.TYPE,'F'))) = 'P' THEN HRM.PKG_SERVICE_BENEFIT.c_prod_salary ELSE NVL(v.ABASIC,0) END ABASIC,
             sbe.REMARKS,
             (SELECT COUNT(1) FROM HRM.EMP_SERVICE_BENEFIT sb WHERE sb.EMP_ID = sbe.EMP_ID AND sb.RECORD_TYPE='FINAL') FCNT,
             (SELECT COUNT(1) FROM HRM.EMP_SERVICE_BENEFIT sb WHERE sb.EMP_ID = sbe.EMP_ID AND sb.RECORD_TYPE='TEMP') TCNT
        FROM HRM.EMP_SB_EMPLOYEE sbe
        INNER JOIN HRM.V_EMP_INFO v ON v.EMP_ID = sbe.EMP_ID
        INNER JOIN HRM.PR_EMPLOYEE_LIST pel ON pel.EMP_ID = v.EMP_ID
        LEFT JOIN HRM.PR_DEPARTMENT prd ON prd.DPT_ID = pel.SEC_ID
       WHERE (v_dpt IS NULL OR v.DPT_ID = v_dpt)
         AND (v_dsg IS NULL OR v.DSG_ID = v_dsg)
         AND (v_emp IS NULL OR sbe.EMP_ID = v_emp)
         AND ((v_flt='ACTIVE_QUEUE' AND sbe.STATUS IN ('PENDING','CALCULATED'))
           OR (v_flt='ALL' AND sbe.STATUS != 'CANCELLED')
           OR (v_flt IN ('PENDING','CALCULATED','ENDED') AND sbe.STATUS = v_flt))
       ORDER BY CASE sbe.STATUS WHEN 'PENDING' THEN 1 WHEN 'CALCULATED' THEN 2 ELSE 3 END, sbe.LAST_WORKING_DAY DESC, v.EMP_CODE
    ) LOOP
      v_mo := HRM.PKG_SERVICE_BENEFIT.get_service_months(r.JDT, r.LWD);
      v_yr := FLOOR(v_mo / 12);
      v_dy := HRM.PKG_SERVICE_BENEFIT.get_entitled_days(v_yr, v_mo);
      IF r.JDT IS NOT NULL AND TRUNC(r.LWD) >= TRUNC(r.JDT) AND r.ABASIC > 0 THEN
        v_nt := HRM.PKG_SERVICE_BENEFIT.calc_notice_pay(r.ABASIC);
        v_nn := v_nt - CASE WHEN v_nt > 10 THEN 10 ELSE 0 END;
      ELSE
        v_nt := 0; v_nn := 0;
      END IF;
      IF v_mo >= 3 AND r.ABASIC > 0 THEN
        v_tb  := HRM.PKG_SERVICE_BENEFIT.calc_option1_benefit(v_yr, v_mo, r.ABASIC);
        v_py  := v_tb - CASE WHEN v_tb > 10 THEN 10 ELSE 0 END;
        v_tb2 := HRM.PKG_SERVICE_BENEFIT.calc_option2_benefit(v_yr, v_mo, r.ABASIC);
        v_py2 := v_tb2 - CASE WHEN v_tb2 > 10 THEN 10 ELSE 0 END;
      ELSE
        v_py := 0; v_py2 := 0;
      END IF;

      apex_json.open_object;
      apex_json.write('sbEmpId', r.SB_EMP_ID); apex_json.write('empId', r.EMP_ID);
      apex_json.write('empCode', r.EMP_CODE); apex_json.write('empName', r.EMP_NAME);
      apex_json.write('desigName', r.DESIG_NAME); apex_json.write('secName', r.SEC_NAME);
      apex_json.write('empStatus', r.EMP_STATUS);
      apex_json.write('joiningDateIso', TO_CHAR(r.JDT,'YYYY-MM-DD'));
      apex_json.write('joiningDateDisp', TO_CHAR(r.JDT,'DD-MON-YYYY'));
      apex_json.write('lwdIso', TO_CHAR(r.LWD,'YYYY-MM-DD'));
      apex_json.write('lwdDisp', TO_CHAR(r.LWD,'DD-MON-YYYY'));
      apex_json.write('endedStatus', r.ENDED_STATUS); apex_json.write('queueStatus', r.QST);
      apex_json.write('serviceMonths', v_mo); apex_json.write('serviceYears', v_yr);
      apex_json.write('abasic', r.ABASIC);
      apex_json.write('deptType', r.DEPT_TYPE);
      apex_json.write('entitledDays', v_dy);
      apex_json.write('payableAmt', v_py);
      apex_json.write('opt2PayableAmt', v_py2);
      apex_json.write('noticeTotalSalary', v_nt);
      apex_json.write('noticeNetPay', v_nn);
      apex_json.write('remarks', r.REMARKS); apex_json.write('finalCnt', r.FCNT); apex_json.write('tempCnt', r.TCNT);
      apex_json.close_object;
    END LOOP;
    apex_json.close_array; apex_json.close_object;
  END;

  PROCEDURE p_update_queue IS
    v_id NUMBER := n(apex_application.g_x02); v_lwd DATE := dt(apex_application.g_x03);
    v_sep VARCHAR2(10) := SUBSTR(TRIM(apex_application.g_x04),1,1);
    v_rem VARCHAR2(500) := SUBSTR(TRIM(apex_application.g_x05),1,500);
    v_eid NUMBER; v_qst VARCHAR2(20); v_est CHAR(1); v_jdt DATE; v_fc NUMBER;
  BEGIN
    IF v_id IS NULL OR v_lwd IS NULL THEN RAISE_APPLICATION_ERROR(-20101, 'Queue ID and Last Working Day are required.'); END IF;
    SELECT sbe.EMP_ID, sbe.STATUS, NVL(e.EMP_STATUS,'I'), e.EMP_JOINING_DATE
      INTO v_eid, v_qst, v_est, v_jdt
      FROM HRM.EMP_SB_EMPLOYEE sbe JOIN HRM.PR_EMPLOYEE_LIST e ON e.EMP_ID = sbe.EMP_ID
     WHERE sbe.SB_EMP_ID = v_id FOR UPDATE OF sbe.LAST_WORKING_DAY;

    IF v_qst != 'PENDING' THEN RAISE_APPLICATION_ERROR(-20102, 'Only PENDING rows can be modified.'); END IF;
    IF v_est != 'A' THEN RAISE_APPLICATION_ERROR(-20103, 'Employee is no longer ACTIVE.'); END IF;
    SELECT COUNT(1) INTO v_fc FROM HRM.EMP_SERVICE_BENEFIT WHERE EMP_ID = v_eid AND RECORD_TYPE='FINAL';
    IF v_fc > 0 THEN RAISE_APPLICATION_ERROR(-20104, 'Employee is already Final Submitted.'); END IF;
    IF v_jdt IS NOT NULL AND TRUNC(v_lwd) < TRUNC(v_jdt) THEN
      RAISE_APPLICATION_ERROR(-20105, 'Last Working Day cannot be earlier than the Joining Date.');
    END IF;

    UPDATE HRM.EMP_SB_EMPLOYEE SET LAST_WORKING_DAY = v_lwd, ENDED_STATUS = v_sep, REMARKS = v_rem WHERE SB_EMP_ID = v_id;
    DELETE FROM HRM.EMP_SERVICE_BENEFIT WHERE EMP_ID = v_eid AND RECORD_TYPE = 'TEMP';
    COMMIT;
    ok_msg('Queue entry updated successfully.');
  END;

  PROCEDURE p_cancel_queue IS
    v_id NUMBER := n(apex_application.g_x02); v_eid NUMBER; v_qst VARCHAR2(20); v_fc NUMBER;
  BEGIN
    SELECT EMP_ID, STATUS INTO v_eid, v_qst FROM HRM.EMP_SB_EMPLOYEE WHERE SB_EMP_ID = v_id FOR UPDATE;
    IF v_qst != 'PENDING' THEN RAISE_APPLICATION_ERROR(-20106, 'Only PENDING queue rows can be removed.'); END IF;
    SELECT COUNT(1) INTO v_fc FROM HRM.EMP_SERVICE_BENEFIT WHERE EMP_ID = v_eid AND RECORD_TYPE='FINAL';
    IF v_fc > 0 THEN RAISE_APPLICATION_ERROR(-20107, 'Cannot remove: already Final Submitted.'); END IF;
    DELETE FROM HRM.EMP_SERVICE_BENEFIT WHERE EMP_ID = v_eid AND RECORD_TYPE = 'TEMP';
    UPDATE HRM.EMP_SB_EMPLOYEE SET STATUS = 'CANCELLED' WHERE SB_EMP_ID = v_id;
    COMMIT;
    ok_msg('Employee removed from Service Benefit queue.');
  END;

  PROCEDURE p_apply(p_mode VARCHAR2) IS
    v_eid NUMBER; v_p NUMBER; v_s NUMBER; v_tp NUMBER := 0; v_ts NUMBER := 0;
  BEGIN
    IF apex_application.g_f01.COUNT = 0 THEN RAISE_APPLICATION_ERROR(-20108, 'Select at least one employee from the Queue.'); END IF;
    FOR i IN 1 .. apex_application.g_f01.COUNT LOOP
      v_eid := n(apex_application.g_f01(i));
      IF v_eid IS NOT NULL THEN
        IF p_mode = 'FINAL' THEN
          HRM.PKG_SERVICE_BENEFIT.process_final(p_emp_id => v_eid, p_user => v_user, p_processed_cnt => v_p, p_skipped_cnt => v_s);
        ELSE
          HRM.PKG_SERVICE_BENEFIT.process_temp(p_calc_date => NULL, p_emp_id => v_eid, p_user => v_user, p_processed_cnt => v_p, p_skipped_cnt => v_s);
        END IF;
        v_tp := v_tp + NVL(v_p,0); v_ts := v_ts + NVL(v_s,0);
      END IF;
    END LOOP;
    COMMIT;
    ok_msg((CASE WHEN p_mode='FINAL' THEN 'Final Submit (Option 1 + Option 2 + Notice Pay)' ELSE 'TEMP Calculation (Option 1 + Option 2 + Notice Pay)' END) || ' completed: ' || v_tp || ' processed, ' || v_ts || ' skipped.');
  END;

  PROCEDURE p_load_benefits IS
    v_dpt NUMBER := n(apex_application.g_x02);
    v_emp NUMBER := n(apex_application.g_x03);
    v_dsg NUMBER := n(apex_application.g_x04);
  BEGIN
    v_started := TRUE;
    apex_json.open_object; apex_json.write('status', 'OK'); apex_json.open_array('rows');
    FOR r IN (
      SELECT SB_ID, SB_EMP_ID, EMP_ID, EMP_CODE, EMP_NAME, DESIG_NAME, SEC_NAME, DEPT_TYPE, RECORD_TYPE, BENEFIT_STATUS,
             EMP_STATUS, QUEUE_STATUS, IS_ELIGIBLE_FINAL, JOINING_DATE, LAST_WORKING_DAY,
             SERVICE_MONTHS, SERVICE_YEARS,
             AGROSS, ABASIC, DAILY_WAGES_RATE, ENTITLED_DAYS,
             TOTAL_BENEFIT, STAMP_AMT, PAYABLE_AMT,
             OPT2_TOTAL_BENEFIT, OPT2_STAMP_AMT, OPT2_PAYABLE_AMT,
             NOTICE_PAY_MONTHS, NOTICE_TOTAL_SALARY, NOTICE_STAMP_AMT, NOTICE_NET_PAY,
             PAID_DATE, REMARKS
        FROM HRM.V_EMP_SERVICE_BENEFIT
       WHERE (v_dpt IS NULL OR DPT_ID = v_dpt)
         AND (v_dsg IS NULL OR DSG_ID = v_dsg)
         AND (v_emp IS NULL OR EMP_ID = v_emp)
       ORDER BY CASE RECORD_TYPE WHEN 'TEMP' THEN 1 ELSE 2 END, LAST_WORKING_DAY DESC, SEC_NAME, EMP_CODE
    ) LOOP
      apex_json.open_object;
      apex_json.write('sbId', r.SB_ID); apex_json.write('sbEmpId', r.SB_EMP_ID); apex_json.write('empId', r.EMP_ID);
      apex_json.write('empCode', r.EMP_CODE); apex_json.write('empName', r.EMP_NAME);
      apex_json.write('desigName', r.DESIG_NAME); apex_json.write('secName', r.SEC_NAME);
      apex_json.write('recordType', r.RECORD_TYPE); apex_json.write('benefitStatus', r.BENEFIT_STATUS);
      apex_json.write('empStatus', r.EMP_STATUS); apex_json.write('queueStatus', r.QUEUE_STATUS);
      apex_json.write('isEligibleFinal', r.IS_ELIGIBLE_FINAL);
      apex_json.write('joiningDateDisp', TO_CHAR(r.JOINING_DATE,'DD-MON-YYYY'));
      apex_json.write('lwdDisp', TO_CHAR(r.LAST_WORKING_DAY,'DD-MON-YYYY'));
      apex_json.write('serviceMonths', r.SERVICE_MONTHS); apex_json.write('serviceYears', r.SERVICE_YEARS);
      apex_json.write('agross', r.AGROSS); apex_json.write('abasic', r.ABASIC);
      apex_json.write('deptType', r.DEPT_TYPE);
      apex_json.write('dailyRate', r.DAILY_WAGES_RATE); apex_json.write('entitledDays', r.ENTITLED_DAYS);
      apex_json.write('totalBenefit', r.TOTAL_BENEFIT); apex_json.write('stampAmt', r.STAMP_AMT); apex_json.write('payableAmt', r.PAYABLE_AMT);
      apex_json.write('opt2TotalBenefit', r.OPT2_TOTAL_BENEFIT); apex_json.write('opt2StampAmt', r.OPT2_STAMP_AMT); apex_json.write('opt2PayableAmt', r.OPT2_PAYABLE_AMT);
      apex_json.write('noticePayMonths', r.NOTICE_PAY_MONTHS); apex_json.write('noticeTotalSalary', r.NOTICE_TOTAL_SALARY); apex_json.write('noticeStampAmt', r.NOTICE_STAMP_AMT); apex_json.write('noticeNetPay', r.NOTICE_NET_PAY);
      apex_json.write('paidDateDisp', TO_CHAR(r.PAID_DATE,'DD-MON-YYYY')); apex_json.write('remarks', r.REMARKS);
      apex_json.close_object;
    END LOOP;
    apex_json.close_array; apex_json.close_object;
  END;
BEGIN
  CASE v_act
    WHEN 'LOAD_DASHBOARD'        THEN p_dashboard;
    WHEN 'LOAD_EMP_LOV'          THEN p_emp_lov;
    WHEN 'LOAD_ACTIVE_EMPLOYEES' THEN p_active_employees;
    WHEN 'SAVE_QUEUE'            THEN p_save_queue;
    WHEN 'LOAD_QUEUE'            THEN p_load_queue;
    WHEN 'UPDATE_QUEUE_ROW'      THEN p_update_queue;
    WHEN 'CANCEL_QUEUE_ROW'      THEN p_cancel_queue;
    WHEN 'APPLY_TEMP'            THEN p_apply('TEMP');
    WHEN 'APPLY_FINAL'           THEN p_apply('FINAL');
    WHEN 'LOAD_BENEFITS'         THEN p_load_benefits;
    WHEN 'FINALIZE_TEMP_ROW'     THEN HRM.PKG_SERVICE_BENEFIT.finalize_temp(n(apex_application.g_x02), v_user); COMMIT; ok_msg('Record final submitted and locked (Option 1 + Option 2 + Notice Pay).');
    WHEN 'DELETE_TEMP_ROW'       THEN HRM.PKG_SERVICE_BENEFIT.delete_temp(n(apex_application.g_x02)); COMMIT; ok_msg('Temporary record deleted.');
    WHEN 'CLEAR_ALL_TEMP'        THEN HRM.PKG_SERVICE_BENEFIT.clear_all_temp(n(apex_application.g_x02), NULL); COMMIT; ok_msg('Temporary calculations cleared (Final records untouched).');
    WHEN 'MARK_PAID_ROW'         THEN HRM.PKG_SERVICE_BENEFIT.mark_paid(n(apex_application.g_x02), dt(apex_application.g_x03, SYSDATE), SUBSTR(TRIM(apex_application.g_x04),1,500), v_user); COMMIT; ok_msg('Record marked as PAID.');
    ELSE RAISE_APPLICATION_ERROR(-20100, 'Unknown AJAX action: ' || NVL(v_act, '<NULL>'));
  END CASE;
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    IF NOT v_started THEN
      apex_json.open_object;
      apex_json.write('status', 'ERROR');
      apex_json.write('message', SUBSTR(SQLERRM, 1, 500));
      apex_json.close_object;
    END IF;
END;
