CLASS zcl_ai_dump_reader DEFINITION PUBLIC CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             dump_date TYPE string, dump_time TYPE string, max_results TYPE i,
           END OF ty_input,
           BEGIN OF ty_dump,
             dump_date TYPE string, dump_time TYPE string, runtime_error TYPE string,
             program_name TYPE string, include_name TYPE string, line TYPE i, position_status TYPE string,
           END OF ty_dump,
           ty_dumps TYPE STANDARD TABLE OF ty_dump WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string, message TYPE string, scope TYPE string, dump_date TYPE string,
             truncated TYPE abap_bool, unavailable TYPE i, dumps TYPE ty_dumps,
           END OF ty_result.
    METHODS read_dump IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
  PROTECTED SECTION.
    TYPES ty_keys TYPE STANDARD TABLE OF snap_key WITH EMPTY KEY.
    METHODS can_display RETURNING VALUE(allowed) TYPE abap_bool.
    METHODS select_keys IMPORTING day TYPE sydatum time_filter TYPE string fetch TYPE i RETURNING VALUE(keys) TYPE ty_keys.
    METHODS read_header IMPORTING key TYPE snap_key RETURNING VALUE(row) TYPE ty_dump
      RAISING cx_parameter_invalid_range cx_runtime_error_exc_auth.
ENDCLASS.

CLASS zcl_ai_dump_reader IMPLEMENTATION.
  METHOD read_dump.
    result-status = 'INVALID_INPUT'.
    DATA(limit) = input-max_results.
    IF limit = 0. limit = 10. ENDIF.
    IF limit < 1 OR limit > 50. result-message = 'max_results must be 1..50 (0 = 10).'. RETURN. ENDIF.
    DATA day TYPE sydatum.
    day = sy-datum.
    IF input-dump_date IS NOT INITIAL.
      IF strlen( input-dump_date ) <> 8 OR input-dump_date CN '0123456789'.
        result-message = 'Use YYYYMMDD in SAP system time.'. RETURN.
      ENDIF.
      day = input-dump_date.
      CALL FUNCTION 'DATE_CHECK_PLAUSIBILITY' EXPORTING date = day EXCEPTIONS plausibility_check_failed = 1 OTHERS = 2.
      IF sy-subrc <> 0 OR day IS INITIAL. result-message = 'Invalid calendar date.'. RETURN. ENDIF.
    ENDIF.
    IF input-dump_time IS NOT INITIAL.
      IF strlen( input-dump_time ) <> 6 OR input-dump_time CN '0123456789'.
        result-message = 'Use HHMMSS in SAP system time.'. RETURN.
      ENDIF.
      IF input-dump_time(2) > '23' OR input-dump_time+2(2) > '59' OR input-dump_time+4(2) > '59'.
        result-message = 'Invalid time of day.'. RETURN.
      ENDIF.
    ENDIF.
    result-dump_date = day. result-scope = 'CURRENT_USER_CURRENT_CLIENT'.
    IF can_display( ) <> abap_true. result-status = 'NO_AUTHORITY'. RETURN. ENDIF.
    " 在数据库限制样本数量。多取一条只用于区分刚好到上限与确实有后续结果。
    DATA(keys) = select_keys( day = day time_filter = input-dump_time fetch = limit + 1 ).
    IF lines( keys ) > limit. DELETE keys INDEX lines( keys ). result-truncated = abap_true. ENDIF.
    LOOP AT keys INTO DATA(key).
      TRY.
          DATA(row) = read_header( key ).
          APPEND row TO result-dumps.
        CATCH cx_runtime_error_exc_auth.
          CLEAR: result-dumps, result-truncated, result-unavailable.
          result-status = 'NO_AUTHORITY'. RETURN.
        CATCH cx_parameter_invalid_range.
          " ST22 保留期清理可能发生在取得目录键与读取定位信息之间。
          ADD 1 TO result-unavailable.
      ENDTRY.
    ENDLOOP.
    IF result-unavailable > 0. result-status = 'PARTIAL'.
    ELSEIF result-dumps IS INITIAL. result-status = 'NOT_FOUND'.
    ELSE. result-status = 'OK'. ENDIF.
  ENDMETHOD.

  METHOD can_display.
    allowed = cl_st22_tools=>check_user_authorization_st22( ).
  ENDMETHOD.

  METHOD select_keys.
    DATA times TYPE RANGE OF syuzeit.
    IF time_filter IS NOT INITIAL. APPEND VALUE #( sign = 'I' option = 'EQ' low = time_filter ) TO times. ENDIF.
    " SNAP_BEG 的键包含客户端，但此视图没有自动客户端隔离。显式绑定登录上下文。
    SELECT datum uzeit ahost uname mandt modno
      INTO CORRESPONDING FIELDS OF TABLE keys UP TO fetch ROWS FROM snap_beg
      WHERE datum = day AND uzeit IN times AND seqno = '000' AND mandt = sy-mandt AND uname = sy-uname
      ORDER BY uzeit DESCENDING ahost ASCENDING modno ASCENDING.
  ENDMETHOD.

  METHOD read_header.
    " 用完整键交给 SAP 标准类，它负责授权和运行错误记录的格式。
    " 即使以后改动候选查询，也只把当前登录用户、当前客户端的键交给 ST22。
    IF key-uname <> sy-uname OR key-mandt <> sy-mandt.
      RAISE EXCEPTION TYPE cx_runtime_error_exc_auth.
    ENDIF.
    DATA(dump) = NEW cl_runtime_error( key = key ).
    DATA: prog TYPE syrepid, incl TYPE syrepid, lineno TYPE i.
    prog = dump->get_current_program( ).
    dump->get_abap_sourceinfo( IMPORTING p_e_include = incl p_e_lineno = lineno ).
    row-dump_date = key-datum. row-dump_time = key-uzeit. row-runtime_error = dump->get_errid( ).
    row-program_name = prog. row-include_name = incl. row-line = lineno.
    IF row-runtime_error IS INITIAL OR incl IS INITIAL OR lineno <= 0.
      row-position_status = 'PARTIAL'.
    ELSE. row-position_status = 'RECORDED'. ENDIF.
  ENDMETHOD.
ENDCLASS.

