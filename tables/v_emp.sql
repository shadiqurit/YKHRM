SELECT ed.END_NO,
         ed.END_NO END_NO1,
         DESIG_NAME,
         SEC_NAME,
         ed.ENDED_DATE,
         ed.EMP_CODE,
         ed.ENDED_STATUS,
         EMP_JOINING_DATE,
         ed.REMARKS,
         ed.EMP_ID
    FROM EMP_ENDED ed, V_EMP_INFO v
   WHERE ed.emp_id = v.emp_id
ORDER BY ENDED_DATE DESC;


CREATE OR REPLACE FORCE VIEW HRM.V_EMP_INFO
AS
    SELECT emp_id,
           dpt_id,
           emp.dsg_id,
           emp_code,
           emp_f_name,
           dsg_title                             desig_name,
           sec_name,
           emp_l_name                            bname,
           emp_grade_id                          grade,
           emp_joining_date,
           f_dt_bn (emp_joining_date)            doj,
           emrg_contact                          emrgc,
           emp_nid                               nid,
           emp_blood_group                       blood,
           f_dt_bn (id_issue)                    issue,
           TO_CHAR (id_issue, 'DD-MON-YYYY')     isdt,
           vill,
           posto,
           thana,
           dist,
           GROSS_SALARY                          bgross,
           BASIC_SALARY                          bbasic,
           agross,
           abasic,
           sec_bangla                            dept,
           emp_status,
           bdsgname                              desig
      FROM pr_employee_list emp, pr_designation des, hrm.pr_section dep
     WHERE emp.dsg_id = des.dsg_id AND emp.dpt_id = dep.sec_id;
