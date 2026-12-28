CLASS zcl_ai_job_reader DEFINITION PUBLIC CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             job_name TYPE string, job_count TYPE string, max_jobs TYPE i, max_steps TYPE i,
             last_days TYPE i, date_from TYPE string, date_to TYPE string, time_basis TYPE string,
             program TYPE string, program_match TYPE string, scheduler TYPE string, all_visible TYPE abap_bool,
             status TYPE string,
           END OF ty_input,
           BEGIN OF ty_step,
             step_number TYPE i, program TYPE string, variant TYPE string, external_step TYPE abap_bool,
             execution_user TYPE string,
           END OF ty_step, ty_steps TYPE STANDARD TABLE OF ty_step WITH EMPTY KEY,
           BEGIN OF ty_job,
             job_name TYPE string, job_count TYPE string, owner TYPE string, client TYPE string, status_code TYPE string,
             planned_date TYPE string, planned_time TYPE string, start_date TYPE string, start_time TYPE string,
             end_date TYPE string, end_time TYPE string, status_name TYPE string,
             runtime_evidence TYPE string, step_execution_status TYPE string,
             matched_steps TYPE ty_steps, matched_steps_status TYPE string,
           END OF ty_job, ty_jobs TYPE STANDARD TABLE OF ty_job WITH EMPTY KEY,
           BEGIN OF ty_filters,
             job_name TYPE string, job_count TYPE string, scheduler TYPE string, all_visible TYPE abap_bool,
             status TYPE string, program TYPE string, program_match TYPE string, time_basis TYPE string,
             date_from TYPE string, date_to TYPE string, end_exclusive TYPE string, window_defaulted TYPE abap_bool,
           END OF ty_filters,
           BEGIN OF ty_result,
             status TYPE string, message TYPE string, scope TYPE string, jobs TYPE ty_jobs,
             more_jobs TYPE abap_bool, steps_status TYPE string, steps TYPE ty_steps,
             step_execution_status TYPE string, coverage_complete TYPE abap_bool, coverage_reasons TYPE string_table,
             filters TYPE ty_filters, observed_utc TYPE timestampl, observed_date TYPE string,
             observed_time TYPE string, system_timezone TYPE string,
           END OF ty_result.
    METHODS read IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
  PROTECTED SECTION.
    METHODS can_display RETURNING VALUE(ok) TYPE abap_bool.
    METHODS other_visibility RETURNING VALUE(visibility) TYPE string.
    METHODS can_show_job IMPORTING header TYPE tbtco visibility TYPE string RETURNING VALUE(ok) TYPE abap_bool.
    METHODS runtime_overlap IMPORTING header TYPE tbtco first TYPE d observed_day TYPE d observed_time TYPE t
      RETURNING VALUE(evidence) TYPE string.
  PRIVATE SECTION.
    CONSTANTS gc_scan_limit TYPE i VALUE 600.
    TYPES: ty_dates TYPE RANGE OF sydatum,
           ty_headers TYPE STANDARD TABLE OF tbtco WITH EMPTY KEY.
    METHODS parse_date IMPORTING text TYPE string RETURNING VALUE(day) TYPE d.
    METHODS observe CHANGING result TYPE ty_result.
    METHODS status_name IMPORTING code TYPE tbtco-status RETURNING VALUE(name) TYPE string.
    METHODS escape_program IMPORTING program TYPE string mode TYPE string RETURNING VALUE(pattern) TYPE string.
    METHODS fetch_steps IMPORTING header TYPE tbtco match_only TYPE abap_bool pattern TYPE string limit TYPE i
      EXPORTING steps TYPE ty_steps status TYPE string.
ENDCLASS.

CLASS zcl_ai_job_reader IMPLEMENTATION.
  METHOD can_display.
    CALL FUNCTION 'AUTHORITY_CHECK_TCODE' EXPORTING tcode = 'SM37' EXCEPTIONS ok = 0 not_ok = 1 OTHERS = 2.
    ok = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD other_visibility.
    AUTHORITY-CHECK OBJECT 'S_BTCH_ADM' ID 'BTCADMIN' FIELD 'Y'.
    IF sy-subrc = 0. visibility = 'ADMIN'. RETURN. ENDIF.
    " DUMMY 只判断是否可能看其他用户的作业。具体作业始终逐条核验其作业组。
    AUTHORITY-CHECK OBJECT 'S_BTCH_JOB' ID 'JOBACTION' FIELD 'SHOW' ID 'JOBGROUP' DUMMY.
    visibility = COND #( WHEN sy-subrc = 0 THEN 'SHOW' ELSE 'OWN' ).
  ENDMETHOD.

  METHOD can_show_job.
    CHECK header-authckman = sy-mandt.
    IF header-sdluname = sy-uname OR visibility = 'ADMIN'. ok = abap_true. RETURN. ENDIF.
    CHECK visibility = 'SHOW'.
    " 与 ED1 SM37 的 CHECK_JOB_SHOW_PRIVILEGE 一致，使用保存的 JOBGROUP 值。
    AUTHORITY-CHECK OBJECT 'S_BTCH_JOB' ID 'JOBACTION' FIELD 'SHOW' ID 'JOBGROUP' FIELD header-jobgroup.
    ok = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD parse_date.
    DATA(value) = condense( text ).
    FIND REGEX '^([0-9]{8}|[0-9]{4}-[0-9]{2}-[0-9]{2})$' IN value.
    CHECK sy-subrc = 0.
    REPLACE ALL OCCURRENCES OF '-' IN value WITH ''.
    day = value.
    CALL FUNCTION 'DATE_CHECK_PLAUSIBILITY' EXPORTING date = day EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0. CLEAR day. ENDIF.
  ENDMETHOD.

  METHOD observe.
    GET TIME STAMP FIELD result-observed_utc.
    DATA zone TYPE tznzone.
    CALL FUNCTION 'GET_SYSTEM_TIMEZONE' IMPORTING timezone = zone EXCEPTIONS OTHERS = 1.
    DATA day TYPE d.
    DATA time TYPE t.
    IF sy-subrc = 0 AND zone IS NOT INITIAL.
      CONVERT TIME STAMP result-observed_utc TIME ZONE zone INTO DATE day TIME time.
      IF sy-subrc = 0. result-system_timezone = zone. ENDIF.
    ENDIF.
    IF result-system_timezone IS INITIAL.
      GET TIME.
      day = sy-datum. time = sy-uzeit.
      result-system_timezone = 'SAP_SERVER_LOCAL'.
    ENDIF.
    result-observed_date = day.
    result-observed_time = time.
  ENDMETHOD.

  METHOD status_name.
    CASE code.
      WHEN 'P'. name = 'SCHEDULED'.
      WHEN 'S'. name = 'RELEASED'.
      WHEN 'Y'. name = 'READY'.
      WHEN 'R'. name = 'ACTIVE'.
      WHEN 'F'. name = 'FINISHED'.
      WHEN 'A'. name = 'CANCELED'.
      WHEN OTHERS. name = 'UNKNOWN'.
    ENDCASE.
  ENDMETHOD.

  METHOD escape_program.
    pattern = program.
    REPLACE ALL OCCURRENCES OF '#' IN pattern WITH '##'.
    REPLACE ALL OCCURRENCES OF '%' IN pattern WITH '#%'.
    REPLACE ALL OCCURRENCES OF '_' IN pattern WITH '#_'.
    IF mode = 'PREFIX' OR mode = 'CONTAINS'. pattern = pattern && '%'. ENDIF.
    IF mode = 'CONTAINS'. pattern = '%' && pattern. ENDIF.
  ENDMETHOD.

  METHOD runtime_overlap.
    " 候选的实际开始日期已由 SQL 限定在窗口末日次日之前。
    IF header-strtdate IS INITIAL.
      IF header-status = 'R' AND observed_day >= first. evidence = 'INCOMPLETE'. ENDIF.
      RETURN.
    ENDIF.
    IF header-status = 'R'.
      IF observed_day >= first AND ( header-strtdate < observed_day
          OR ( header-strtdate = observed_day AND header-strttime <= observed_time ) ).
        evidence = 'OBSERVED_ACTIVE'.
      ENDIF.
    ELSEIF header-enddate IS INITIAL.
      evidence = COND #( WHEN header-strtdate >= first THEN 'START_OBSERVED' ELSE 'INCOMPLETE' ).
    ELSEIF header-enddate < header-strtdate
        OR ( header-enddate = header-strtdate AND header-endtime < header-strttime ).
      evidence = 'INCOMPLETE'.
    ELSEIF header-strtdate >= first OR header-enddate > first
        OR ( header-enddate = first AND header-endtime > '000000' ).
      evidence = 'RECORDED_INTERVAL'.
    ENDIF.
  ENDMETHOD.

  METHOD fetch_steps.
    DATA details TYPE STANDARD TABLE OF tbtcp WITH EMPTY KEY.
    DATA(fetch) = limit + 1.
    " 重读作业头约束，避免授权检查后客户端、调度者或作业组变化时返回步骤。
    IF match_only = abap_true.
      SELECT s~stepcount s~progname s~xpgflag s~authcknam
        INTO CORRESPONDING FIELDS OF TABLE details UP TO fetch ROWS
        FROM tbtcp AS s INNER JOIN tbtco AS h ON h~jobname = s~jobname AND h~jobcount = s~jobcount
        WHERE h~jobname = header-jobname AND h~jobcount = header-jobcount AND h~authckman = sy-mandt
          AND h~sdluname = header-sdluname AND h~jobgroup = header-jobgroup
          AND s~xpgflag = space AND s~progname LIKE pattern ESCAPE '#'
        ORDER BY s~stepcount.
    ELSE.
      SELECT s~stepcount s~progname s~variant s~xpgflag s~authcknam
        INTO CORRESPONDING FIELDS OF TABLE details UP TO fetch ROWS
        FROM tbtcp AS s INNER JOIN tbtco AS h ON h~jobname = s~jobname AND h~jobcount = s~jobcount
        WHERE h~jobname = header-jobname AND h~jobcount = header-jobcount AND h~authckman = sy-mandt
          AND h~sdluname = header-sdluname AND h~jobgroup = header-jobgroup
        ORDER BY s~stepcount.
    ENDIF.
    status = 'COMPLETE'.
    LOOP AT details INTO DATA(detail).
      IF sy-tabix > limit. status = 'LIMIT'. EXIT. ENDIF.
      APPEND VALUE #( step_number = detail-stepcount program = detail-progname variant = detail-variant
        execution_user = detail-authcknam external_step = boolc( detail-xpgflag IS NOT INITIAL ) ) TO steps.
    ENDLOOP.
  ENDMETHOD.

  METHOD read.
    result-status = 'INVALID_INPUT'.
    result-scope = 'CURRENT_SCHEDULER_CURRENT_CLIENT'.
    result-steps_status = 'NOT_REQUESTED'.
    DATA(filters) = VALUE ty_filters(
      job_name = to_upper( input-job_name ) job_count = to_upper( input-job_count )
      scheduler = to_upper( condense( input-scheduler ) ) all_visible = input-all_visible
      status = to_upper( condense( input-status ) ) program = to_upper( condense( input-program ) )
      program_match = to_upper( condense( input-program_match ) ) time_basis = to_upper( condense( input-time_basis ) ) ).
    IF strlen( filters-job_name ) > 32 OR filters-job_name CA '*?+'
       OR input-max_jobs < 0 OR input-max_jobs > 20 OR input-max_steps < 0 OR input-max_steps > 50.
      result-message = 'Use an exact job name, max_jobs 1–20 and max_steps 1–50 (0 selects defaults).'. RETURN.
    ENDIF.
    IF filters-job_count IS NOT INITIAL AND
       ( filters-job_name IS INITIAL OR strlen( filters-job_count ) <> 8
          OR filters-job_count CN '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ' ).
      result-message = 'An exact run needs job_name and the eight-character SAP job_count; keep leading zeros.'. RETURN.
    ENDIF.
    IF strlen( filters-scheduler ) > 12 OR filters-scheduler CA '*?+'
        OR ( filters-all_visible = abap_true AND filters-scheduler IS NOT INITIAL ).
      result-message = 'Use one exact scheduler or all_visible.'. RETURN.
    ENDIF.
    IF filters-program IS INITIAL AND filters-program_match = 'EXACT'. CLEAR filters-program_match. ENDIF.
    IF strlen( filters-program ) > 40 OR
       ( filters-program IS INITIAL AND filters-program_match IS NOT INITIAL ).
      result-message = 'Specify a program name of up to 40 characters when selecting a match mode.'. RETURN.
    ENDIF.
    IF filters-program IS NOT INITIAL AND filters-program_match IS INITIAL. filters-program_match = 'EXACT'. ENDIF.
    IF filters-program_match IS NOT INITIAL AND filters-program_match <> 'EXACT'
        AND filters-program_match <> 'PREFIX' AND filters-program_match <> 'CONTAINS'.
      result-message = 'program_match must be EXACT, PREFIX or CONTAINS.'. RETURN.
    ENDIF.
    IF filters-time_basis IS NOT INITIAL AND filters-time_basis <> 'ACTUAL_START'
       AND filters-time_basis <> 'PLANNED_START' AND filters-time_basis <> 'RUN_OVERLAP'.
      result-message = 'time_basis must be ACTUAL_START, PLANNED_START or RUN_OVERLAP.'. RETURN.
    ENDIF.
    DATA statuses TYPE RANGE OF tbtco-status.
    DATA legacy TYPE abap_bool.
    legacy = boolc( filters-job_name IS NOT INITIAL AND filters-program IS INITIAL
      AND filters-scheduler IS INITIAL AND filters-all_visible = abap_false
      AND ( filters-status IS INITIAL OR filters-status = 'ALL' )
      AND ( filters-time_basis IS INITIAL OR filters-time_basis = 'ACTUAL_START' )
      AND input-last_days = 0 AND input-date_from IS INITIAL AND input-date_to IS INITIAL ).
    IF filters-status IS INITIAL. filters-status = 'ALL'. ENDIF.
    CASE filters-status.
      WHEN 'ALL'.
      WHEN 'NON_ACTIVE'. APPEND VALUE #( sign = 'I' option = 'NE' low = 'R' ) TO statuses.
      WHEN 'NOT_STARTED'.
        statuses = VALUE #( ( sign = 'I' option = 'EQ' low = 'P' ) ( sign = 'I' option = 'EQ' low = 'S' )
                            ( sign = 'I' option = 'EQ' low = 'Y' ) ).
      WHEN OTHERS.
        DATA code TYPE tbtco-status.
        CASE filters-status.
          WHEN 'SCHEDULED'. code = 'P'.
          WHEN 'RELEASED'. code = 'S'.
          WHEN 'READY'. code = 'Y'.
          WHEN 'ACTIVE'. code = 'R'.
          WHEN 'FINISHED'. code = 'F'.
          WHEN 'CANCELED'. code = 'A'.
          WHEN OTHERS.
            result-message = 'Use ALL, ACTIVE, NON_ACTIVE, NOT_STARTED, SCHEDULED, RELEASED, READY, FINISHED or CANCELED.'.
            RETURN.
        ENDCASE.
        APPEND VALUE #( sign = 'I' option = 'EQ' low = code ) TO statuses.
    ENDCASE.
    IF input-last_days < 0 OR input-last_days > 366
        OR ( input-last_days > 0 AND ( input-date_from IS NOT INITIAL OR input-date_to IS NOT INITIAL ) ).
      result-message = 'Use last_days 1–366 or a date interval, not both.'. RETURN.
    ENDIF.
    " A waiting status describes the current header. Only NOT_STARTED also requires a missing actual start.
    DATA waiting TYPE abap_bool.
    waiting = boolc( filters-status = 'NOT_STARTED' OR filters-status = 'SCHEDULED'
                  OR filters-status = 'RELEASED' OR filters-status = 'READY' ).
    DATA: first TYPE d, last TYPE d, after_last TYPE d.
    observe( CHANGING result = result ).
    DATA(day) = CONV d( result-observed_date ).
    DATA(time) = CONV t( result-observed_time ).
    IF input-date_from IS NOT INITIAL OR input-date_to IS NOT INITIAL.
      first = parse_date( input-date_from ).
      last = parse_date( input-date_to ).
      IF first IS INITIAL OR last IS INITIAL OR first > last OR last = '99991231'.
        result-message = 'Supply a valid date_from and date_to in chronological order.'. RETURN.
      ENDIF.
    ELSE.
      DATA(days) = input-last_days.
      IF days = 0 AND legacy = abap_false AND filters-job_count IS INITIAL
          AND filters-status <> 'ACTIVE' AND waiting = abap_false.
        days = 3.
        filters-window_defaulted = abap_true.
      ENDIF.
      IF days > 0. first = day - days + 1. last = day. ENDIF.
    ENDIF.
    DATA: start_days TYPE ty_dates, planned_days TYPE ty_dates, end_days TYPE ty_dates.
    IF first IS NOT INITIAL.
      after_last = last + 1.
      filters-date_from = first. filters-date_to = last. filters-end_exclusive = after_last.
      IF filters-time_basis IS INITIAL.
        filters-time_basis = COND #( WHEN waiting = abap_true THEN 'PLANNED_START' ELSE 'ACTUAL_START' ).
      ENDIF.
      CASE filters-time_basis.
        WHEN 'ACTUAL_START'. APPEND VALUE #( sign = 'I' option = 'BT' low = first high = last ) TO start_days.
        WHEN 'PLANNED_START'. APPEND VALUE #( sign = 'I' option = 'BT' low = first high = last ) TO planned_days.
        WHEN 'RUN_OVERLAP'.
          start_days = VALUE #( ( sign = 'I' option = 'LT' low = after_last ) ).
          end_days = VALUE #( ( sign = 'I' option = 'GE' low = first ) ( sign = 'I' option = 'EQ' low = '00000000' )
                                ( sign = 'I' option = 'EQ' low = space ) ).
      ENDCASE.
    ELSE.
      filters-time_basis = 'UNRESTRICTED'.
    ENDIF.
    IF filters-status = 'NOT_STARTED'.
      " 实际开始条件总是附加到状态条件。要求实际开始或运行重叠时，时间条件仍保持交集。
      " Job dates can be space-filled or initial. An explicit actual/overlap interval requires a real start.
      IF first IS INITIAL OR filters-time_basis = 'PLANNED_START'.
        start_days = VALUE #( ( sign = 'I' option = 'EQ' low = '00000000' )
                              ( sign = 'I' option = 'EQ' low = space ) ).
      ENDIF.
    ENDIF.
    result-filters = filters.
    IF can_display( ) = abap_false.
      result-status = 'NO_AUTHORITY'. RETURN.
    ENDIF.
    DATA visibility TYPE string VALUE 'OWN'.
    IF filters-all_visible = abap_true OR ( filters-scheduler IS NOT INITIAL AND filters-scheduler <> sy-uname ).
      visibility = other_visibility( ).
    ENDIF.
    IF filters-scheduler IS NOT INITIAL AND filters-scheduler <> sy-uname AND visibility = 'OWN'.
      result-status = 'NO_AUTHORITY'.
      result-message = 'Displaying jobs scheduled by another user requires SM37 display authorization.'. RETURN.
    ENDIF.
    DATA owners TYPE RANGE OF tbtco-sdluname.
    IF filters-all_visible = abap_true AND visibility <> 'OWN'.
      result-scope = 'VISIBLE_SCHEDULERS_CURRENT_CLIENT'.
    ELSE.
      IF filters-scheduler IS INITIAL. filters-scheduler = sy-uname. ENDIF.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = filters-scheduler ) TO owners.
      IF filters-scheduler <> sy-uname. result-scope = 'REQUESTED_SCHEDULER_CURRENT_CLIENT'. ENDIF.
    ENDIF.
    result-filters = filters.
    DATA: names TYPE RANGE OF tbtco-jobname, counts TYPE RANGE OF tbtco-jobcount.
    IF filters-job_name IS NOT INITIAL. APPEND VALUE #( sign = 'I' option = 'EQ' low = filters-job_name ) TO names. ENDIF.
    IF filters-job_count IS NOT INITIAL. APPEND VALUE #( sign = 'I' option = 'EQ' low = filters-job_count ) TO counts. ENDIF.
    DATA(headers) = VALUE ty_headers( ).
    DATA(pattern) = escape_program( program = filters-program mode = filters-program_match ).
    DATA(scan_count) = gc_scan_limit + 1.
    " 先应用可索引范围和程序存在条件。作业头作为外层查询，多个步骤只生成一条候选。
    IF filters-program IS INITIAL.
      SELECT jobname jobcount sdluname authckman jobgroup status sdlstrtdt sdlstrttm strtdate strttime enddate endtime
        INTO CORRESPONDING FIELDS OF TABLE headers UP TO scan_count ROWS FROM tbtco
        WHERE authckman = sy-mandt AND sdluname IN owners AND jobname IN names AND jobcount IN counts
          AND status IN statuses AND strtdate IN start_days AND sdlstrtdt IN planned_days
          AND ( enddate IN end_days OR status = 'R' )
        ORDER BY sdldate DESCENDING sdltime DESCENDING jobcount DESCENDING jobname ASCENDING.
    ELSE.
      SELECT h~jobname h~jobcount h~sdluname h~authckman h~jobgroup h~status h~sdlstrtdt h~sdlstrttm
             h~strtdate h~strttime h~enddate h~endtime
        INTO CORRESPONDING FIELDS OF TABLE headers UP TO scan_count ROWS FROM tbtco AS h
        WHERE h~authckman = sy-mandt AND h~sdluname IN owners AND h~jobname IN names AND h~jobcount IN counts
          AND h~status IN statuses AND h~strtdate IN start_days AND h~sdlstrtdt IN planned_days
          AND ( h~enddate IN end_days OR h~status = 'R' )
          AND EXISTS ( SELECT * FROM tbtcp AS s WHERE s~jobname = h~jobname AND s~jobcount = h~jobcount
                         AND s~xpgflag = space AND s~progname LIKE pattern ESCAPE '#' )
        ORDER BY h~sdldate DESCENDING h~sdltime DESCENDING h~jobcount DESCENDING h~jobname ASCENDING.
    ENDIF.
    DATA(job_limit) = COND i( WHEN input-max_jobs = 0 THEN 5 ELSE input-max_jobs ).
    DATA(step_limit) = COND i( WHEN input-max_steps = 0 THEN 20 ELSE input-max_steps ).
    DATA incomplete_time TYPE abap_bool.
    LOOP AT headers INTO DATA(header) TO gc_scan_limit.
      CHECK can_show_job( header = header visibility = visibility ) = abap_true.
      IF header-strtdate = space. CLEAR header-strtdate. ENDIF.
      IF header-enddate = space. CLEAR header-enddate. ENDIF.
      IF header-sdlstrtdt = space. CLEAR header-sdlstrtdt. ENDIF.
      IF filters-status = 'NOT_STARTED' AND ( header-strtdate IS NOT INITIAL
          OR ( first IS NOT INITIAL AND filters-time_basis <> 'PLANNED_START' ) ). CONTINUE. ENDIF.
      DATA(runtime) = CONV string( '' ).
      IF filters-time_basis = 'RUN_OVERLAP'.
        runtime = runtime_overlap( header = header first = first observed_day = day observed_time = time ).
        IF runtime = 'INCOMPLETE'. incomplete_time = abap_true. CONTINUE. ENDIF.
        CHECK runtime IS NOT INITIAL.
      ENDIF.
      DATA(job) = VALUE ty_job( job_name = header-jobname job_count = header-jobcount owner = header-sdluname
        client = header-authckman status_code = header-status status_name = status_name( header-status )
        planned_date = header-sdlstrtdt planned_time = header-sdlstrttm
        start_date = header-strtdate start_time = header-strttime end_date = header-enddate end_time = header-endtime
        runtime_evidence = runtime step_execution_status = 'UNVERIFIED' ).
      IF filters-program IS NOT INITIAL.
        fetch_steps( EXPORTING header = header match_only = abap_true pattern = pattern limit = step_limit
          IMPORTING steps = job-matched_steps status = job-matched_steps_status ).
        IF job-matched_steps IS INITIAL.
          IF NOT line_exists( result-coverage_reasons[ table_line = 'JOB_CHANGED_DURING_QUERY' ] ).
            APPEND 'JOB_CHANGED_DURING_QUERY' TO result-coverage_reasons.
          ENDIF.
          CONTINUE.
        ENDIF.
      ENDIF.
      IF lines( result-jobs ) >= job_limit. result-more_jobs = abap_true. EXIT. ENDIF.
      APPEND job TO result-jobs.
      IF filters-job_count IS NOT INITIAL.
        fetch_steps( EXPORTING header = header match_only = abap_false pattern = pattern limit = step_limit
          IMPORTING steps = result-steps status = result-steps_status ).
        result-step_execution_status = 'UNVERIFIED'.
      ENDIF.
    ENDLOOP.
    IF result-more_jobs = abap_false AND lines( headers ) > gc_scan_limit.
      APPEND 'SCAN_LIMIT' TO result-coverage_reasons.
    ENDIF.
    IF incomplete_time = abap_true.
      APPEND 'INCOMPLETE_RUNTIME_INTERVAL' TO result-coverage_reasons.
    ENDIF.
    " Keep per-step completeness independent from the existence of additional job headers.
    IF result-steps_status = 'LIMIT' OR line_exists( result-jobs[ matched_steps_status = 'LIMIT' ] ).
      APPEND 'STEP_LIST_LIMIT' TO result-coverage_reasons.
    ENDIF.
    result-coverage_complete = boolc( result-coverage_reasons IS INITIAL AND result-more_jobs = abap_false ).
    IF result-coverage_reasons IS NOT INITIAL.
      result-status = 'PARTIAL'.
      result-message = 'Coverage is incomplete. Missing jobs or steps cannot be ruled out.'.
    ELSEIF result-jobs IS NOT INITIAL.
      result-status = 'OK'.
    ELSEIF visibility <> 'OWN' AND filters-job_count IS NOT INITIAL.
      result-status = 'NOT_FOUND_OR_NOT_VISIBLE'.
    ELSE.
      result-status = 'NOT_FOUND'.
    ENDIF.
    IF result-more_jobs = abap_true.
      APPEND 'JOB_LIST_LIMIT' TO result-coverage_reasons.
      IF result-status = 'OK'.
        result-message = 'The returned job list is limited. At least one additional visible job matched.'.
      ENDIF.
    ENDIF.
  ENDMETHOD.
ENDCLASS.
