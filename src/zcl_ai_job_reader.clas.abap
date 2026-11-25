CLASS zcl_ai_job_reader DEFINITION PUBLIC CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             job_name TYPE string, job_count TYPE string, max_jobs TYPE i, max_steps TYPE i,
           END OF ty_input,
           BEGIN OF ty_step,
             step_number TYPE i, program TYPE string, variant TYPE string, external_step TYPE abap_bool,
           END OF ty_step, ty_steps TYPE STANDARD TABLE OF ty_step WITH EMPTY KEY,
           BEGIN OF ty_job,
             job_name TYPE string, job_count TYPE string, owner TYPE string, client TYPE string, status_code TYPE string,
             planned_date TYPE string, planned_time TYPE string, start_date TYPE string, start_time TYPE string,
             end_date TYPE string, end_time TYPE string,
           END OF ty_job, ty_jobs TYPE STANDARD TABLE OF ty_job WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string, message TYPE string, scope TYPE string, jobs TYPE ty_jobs,
             more_jobs TYPE abap_bool, steps_status TYPE string, steps TYPE ty_steps,
           END OF ty_result.
    METHODS read IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
  PROTECTED SECTION.
    METHODS can_display RETURNING VALUE(ok) TYPE abap_bool.
ENDCLASS.

CLASS zcl_ai_job_reader IMPLEMENTATION.
  METHOD can_display.
    CALL FUNCTION 'AUTHORITY_CHECK_TCODE' EXPORTING tcode = 'SM37' EXCEPTIONS ok = 0 not_ok = 1 OTHERS = 2.
    ok = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD read.
    DATA: name TYPE tbtco-jobname, counts TYPE RANGE OF tbtco-jobcount,
          headers TYPE STANDARD TABLE OF tbtco WITH EMPTY KEY, details TYPE STANDARD TABLE OF tbtcp WITH EMPTY KEY.
    result-status = 'INVALID_INPUT'. result-scope = 'CURRENT_SCHEDULER_CURRENT_CLIENT'.
    IF input-job_name IS INITIAL OR strlen( input-job_name ) > 32 OR input-job_name CA '*?+'
       OR input-max_jobs < 0 OR input-max_jobs > 20 OR input-max_steps < 0 OR input-max_steps > 50.
      result-message = 'Use an exact job name, max_jobs 1-20 and max_steps 1-50 (0 selects defaults).'. RETURN.
    ENDIF.
    name = to_upper( input-job_name ).
    IF input-job_count IS NOT INITIAL.
      IF strlen( input-job_count ) <> 8 OR input-job_count CN '0123456789'.
        result-message = 'job_count must contain exactly eight digits.'. RETURN.
      ENDIF.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = input-job_count ) TO counts.
    ENDIF.
    IF can_display( ) IS INITIAL. result-status = 'NO_AUTHORITY'. RETURN. ENDIF.
    DATA(job_limit) = input-max_jobs. IF job_limit = 0. job_limit = 5. ENDIF.
    DATA(step_limit) = input-max_steps. IF step_limit = 0. step_limit = 20. ENDIF.
    DATA(fetch) = job_limit + 1.
    " TBTCO 的键中没有 MANDT。SM37 使用 AUTHCKMAN 限定后台客户端，SDLUNAME 是调度者。
    SELECT jobname jobcount sdluname authckman status sdlstrtdt sdlstrttm strtdate strttime enddate endtime
      INTO CORRESPONDING FIELDS OF TABLE headers UP TO fetch ROWS FROM tbtco
      WHERE jobname = name AND jobcount IN counts AND authckman = sy-mandt AND sdluname = sy-uname
      ORDER BY sdldate DESCENDING sdltime DESCENDING jobcount DESCENDING.
    IF headers IS INITIAL. result-status = 'NOT_FOUND'. RETURN. ENDIF.
    result-status = 'OK'. result-steps_status = 'NOT_REQUESTED'.
    LOOP AT headers INTO DATA(header).
      IF sy-tabix > job_limit. result-more_jobs = abap_true. EXIT. ENDIF.
      APPEND VALUE #( job_name = header-jobname job_count = header-jobcount owner = header-sdluname client = header-authckman
        status_code = header-status planned_date = header-sdlstrtdt planned_time = header-sdlstrttm
        start_date = header-strtdate start_time = header-strttime end_date = header-enddate end_time = header-endtime ) TO result-jobs.
    ENDLOOP.
    IF input-job_count IS INITIAL. RETURN. ENDIF.
    fetch = step_limit + 1.
    " 查询步骤时再次联接受限的作业头。只提取步骤名称，不读取命令参数或假脱机正文。
    SELECT s~stepcount s~progname s~variant s~xpgflag INTO CORRESPONDING FIELDS OF TABLE details UP TO fetch ROWS
      FROM tbtcp AS s INNER JOIN tbtco AS h ON h~jobname = s~jobname AND h~jobcount = s~jobcount
      WHERE h~jobname = name AND h~jobcount IN counts AND h~authckman = sy-mandt AND h~sdluname = sy-uname
      ORDER BY s~stepcount.
    result-steps_status = 'COMPLETE'.
    LOOP AT details INTO DATA(detail).
      IF sy-tabix > step_limit. result-steps_status = 'LIMIT'. EXIT. ENDIF.
      APPEND VALUE #( step_number = detail-stepcount program = detail-progname variant = detail-variant
        external_step = boolc( detail-xpgflag IS NOT INITIAL ) ) TO result-steps.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.

