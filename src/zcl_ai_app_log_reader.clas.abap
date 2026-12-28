CLASS zcl_ai_app_log_reader DEFINITION PUBLIC CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             object TYPE string, subobject TYPE string, date_from TYPE string, date_to TYPE string,
             external_id TYPE string, created_by TYPE string, log_number TYPE string,
             max_logs TYPE i, max_messages TYPE i,
           END OF ty_input,
           BEGIN OF ty_msg,
             sequence TYPE i, msg_type TYPE string, msg_id TYPE string, msg_no TYPE string, short_text TYPE string,
           END OF ty_msg, ty_messages TYPE STANDARD TABLE OF ty_msg WITH EMPTY KEY,
           BEGIN OF ty_log,
             log_number TYPE string, object TYPE string, subobject TYPE string, external_id TYPE string,
             created_by TYPE string, log_date TYPE string, log_time TYPE string, program TYPE string,
             tcode TYPE string, run_mode TYPE string, message_status TYPE string, messages TYPE ty_messages,
           END OF ty_log, ty_logs TYPE STANDARD TABLE OF ty_log WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string, message TYPE string, more_logs TYPE string, logs TYPE ty_logs,
           END OF ty_result.
    METHODS read IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
  PROTECTED SECTION.
    METHODS can_display IMPORTING obj TYPE balhdr-object subobj TYPE balhdr-subobject RETURNING VALUE(ok) TYPE abap_bool.
    METHODS header_allowed IMPORTING header TYPE bal_s_log RETURNING VALUE(ok) TYPE abap_bool.
    TYPES ty_headers TYPE STANDARD TABLE OF balhdr WITH EMPTY KEY.
    METHODS collect IMPORTING headers TYPE ty_headers log_limit TYPE i msg_limit TYPE i RETURNING VALUE(result) TYPE ty_result.
    METHODS read_candidate IMPORTING header TYPE balhdr limit TYPE i probe_only TYPE abap_bool
      EXPORTING state TYPE string entry TYPE ty_log.
  PRIVATE SECTION.
    METHODS valid_date IMPORTING value TYPE string RETURNING VALUE(ok) TYPE abap_bool.
    METHODS verify_header IMPORTING candidate TYPE balhdr RETURNING VALUE(state) TYPE string.
ENDCLASS.

CLASS zcl_ai_app_log_reader IMPLEMENTATION.
  METHOD valid_date.
    IF strlen( value ) <> 8 OR value CN '0123456789'. RETURN. ENDIF.
    CALL FUNCTION 'DATE_CHECK_PLAUSIBILITY' EXPORTING date = CONV d( value )
      EXCEPTIONS plausibility_check_failed = 1 OTHERS = 2.
    ok = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD can_display.
    AUTHORITY-CHECK OBJECT 'S_APPL_LOG' ID 'ALG_OBJECT' FIELD obj
      ID 'ALG_SUBOBJ' FIELD subobj ID 'ACTVT' FIELD '03'.
    ok = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD header_allowed.
    DATA extension TYPE REF TO sbal_authority_restriction.
    DATA denied TYPE boolean.
    TRY.
        GET BADI extension FILTERS sbal_auth_filter_object = header-object
          sbal_auth_filter_subobject = header-subobject.
        CALL BADI extension->is_log_access_denied EXPORTING is_bal_log = header CHANGING cv_no_auth = denied.
      CATCH cx_badi_not_implemented.
        " 与 SLG1 相同，此对象没有适用的增强实现时采用基础显示权限。
    ENDTRY.
    ok = boolc( denied IS INITIAL ).
  ENDMETHOD.

  METHOD verify_header.
    DATA: actual TYPE bal_s_log, persisted TYPE boolean, client TYPE mandt, number TYPE balognr.
    DATA modified TYPE boolean.
    state = 'HIDDEN'.
    CALL FUNCTION 'BAL_LOG_HDR_READ' EXPORTING i_log_handle = candidate-log_handle
      IMPORTING e_s_log = actual e_exists_on_db = persisted e_saved_in_client = client e_lognumber = number e_is_modified = modified
      EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0. state = 'UNAVAILABLE'. RETURN. ENDIF.
    IF persisted IS INITIAL OR modified = abap_true OR client <> sy-mandt OR number <> candidate-lognumber. RETURN. ENDIF.
    IF actual-object <> candidate-object OR actual-subobject <> candidate-subobject
       OR actual-extnumber <> candidate-extnumber OR actual-aluser <> candidate-aluser
       OR actual-aldate <> candidate-aldate OR actual-altime <> candidate-altime. RETURN. ENDIF.
    IF can_display( obj = actual-object subobj = actual-subobject ) = abap_true AND header_allowed( actual ) = abap_true.
      state = 'VISIBLE'.
    ENDIF.
  ENDMETHOD.

  METHOD read_candidate.
    DATA: headers TYPE balhdr_t, handles TYPE bal_t_msgh, loaded TYPE bal_t_logh,
          msg TYPE bal_s_msg, short_text TYPE c LENGTH 255, owned TYPE abap_bool,
          authorized TYPE abap_bool, cleanup_failed TYPE abap_bool.
    CLEAR entry. state = 'HIDDEN'.
    IF header-mandant <> sy-mandt. RETURN. ENDIF.
    APPEND header TO headers.
    TRY.
        " 先只载入日志头及其上下文，给权限增强传入与 SLG1 相同的完整结构。
        " 内存中已有的句柄可能属于业务调用方。遇到这种情况保持原内存状态。
        CALL FUNCTION 'BAL_DB_LOAD' EXPORTING i_t_log_header = headers i_client = sy-mandt
          i_do_not_load_messages = abap_true i_exception_if_already_loaded = abap_true
          IMPORTING e_t_log_handle = loaded EXCEPTIONS OTHERS = 1.
        IF sy-subrc <> 0 OR NOT line_exists( loaded[ table_line = header-log_handle ] ).
          " 已有的内存句柄属于调用方。只有能验证完整头和权限才对外报告读取受限。
          IF verify_header( header ) = 'VISIBLE'. state = 'UNAVAILABLE'. ENDIF.
          RETURN.
        ENDIF.
        owned = abap_true.
        " 第一次核对未确认可见时不披露候选。第二次载入仍须复核，拒绝时清空已填的头。
        IF verify_header( header ) = 'VISIBLE'.
          authorized = abap_true.
          state = 'VISIBLE'.
        ENDIF.
        IF authorized = abap_true AND probe_only IS INITIAL.
          entry = VALUE #( log_number = header-lognumber object = header-object subobject = header-subobject
            external_id = header-extnumber created_by = header-aluser log_date = header-aldate log_time = header-altime
            program = header-alprog tcode = header-altcode run_mode = header-almode message_status = 'COMPLETE' ).
          IF header-last_msgnr > 2000 OR header-msg_cnt_al > 2000 OR header-db_version <> '0001'.
            " 标准接口整份解压，超过此界限仅返回已授权的日志头。
            entry-message_status = 'LOAD_LIMIT'.
          ELSEIF limit = 0.
            IF header-msg_cnt_al > 0. entry-message_status = 'LIMIT'. ENDIF.
          ELSE.
            CALL FUNCTION 'BAL_LOG_REFRESH' EXPORTING i_log_handle = header-log_handle EXCEPTIONS OTHERS = 1.
            IF sy-subrc <> 0.
              state = 'UNAVAILABLE'.
            ELSE.
              CLEAR: owned, loaded.
              CALL FUNCTION 'BAL_DB_LOAD' EXPORTING i_t_log_header = headers i_client = sy-mandt
                i_exception_if_already_loaded = abap_true IMPORTING e_t_log_handle = loaded e_t_msg_handle = handles
                EXCEPTIONS OTHERS = 1.
              IF sy-subrc <> 0 OR NOT line_exists( loaded[ table_line = header-log_handle ] ).
                state = 'UNAVAILABLE'.
              ELSE.
                owned = abap_true.
                state = verify_header( header ).
                IF state = 'VISIBLE'.
                  " BAL_T_MSGH 按日志句柄和消息序号排序。
                  LOOP AT handles INTO DATA(handle) WHERE log_handle = header-log_handle.
                    IF lines( entry-messages ) >= limit. entry-message_status = 'LIMIT'. EXIT. ENDIF.
                    CLEAR: msg, short_text.
                    TRY.
                        CALL FUNCTION 'BAL_LOG_MSG_READ' EXPORTING i_s_msg_handle = handle
                          IMPORTING e_s_msg = msg e_txt_msg = short_text EXCEPTIONS OTHERS = 1.
                        IF sy-subrc <> 0. entry-message_status = 'READ_FAILURE'. EXIT. ENDIF.
                      CATCH cx_root.
                        " 中间消息读取失败，保留已验证的日志头和连续消息，不跨过断点。
                        entry-message_status = 'READ_FAILURE'. EXIT.
                    ENDTRY.
                    APPEND VALUE #( sequence = handle-msgnumber msg_type = msg-msgty msg_id = msg-msgid
                      msg_no = msg-msgno short_text = short_text ) TO entry-messages.
                  ENDLOOP.
                ENDIF.
              ENDIF.
            ENDIF.
          ENDIF.
        ENDIF.
      CATCH cx_root.
        state = COND #( WHEN authorized = abap_true THEN 'UNAVAILABLE' ELSE 'HIDDEN' ).
    ENDTRY.
    IF owned = abap_true.
      TRY.
          CALL FUNCTION 'BAL_LOG_REFRESH' EXPORTING i_log_handle = header-log_handle EXCEPTIONS OTHERS = 1.
          IF sy-subrc <> 0. cleanup_failed = abap_true. ENDIF.
        CATCH cx_root.
          cleanup_failed = abap_true.
      ENDTRY.
      IF cleanup_failed = abap_true AND state = 'VISIBLE'.
        IF probe_only = abap_true.
          state = 'UNAVAILABLE'.
        ELSEIF entry-message_status = 'COMPLETE'.
          entry-message_status = 'READ_FAILURE'.
        ENDIF.
      ENDIF.
    ENDIF.
    IF state <> 'VISIBLE'. CLEAR entry. ENDIF.
  ENDMETHOD.

  METHOD read.
    DATA: obj TYPE balhdr-object, subobj TYPE balhdr-subobject, lo TYPE d, hi TYPE d,
          ext TYPE RANGE OF balhdr-extnumber, usr TYPE RANGE OF balhdr-aluser, num TYPE RANGE OF balhdr-lognumber,
          headers TYPE ty_headers.
    result-status = 'INVALID_INPUT'.
    result-message = 'Use exact object and subobject, inclusive YYYYMMDD dates (1-7 days), and valid limits.'.
    IF input-object IS INITIAL OR strlen( input-object ) > 20 OR input-object CA '*+? '
       OR input-subobject IS INITIAL OR strlen( input-subobject ) > 20 OR input-subobject CA '*+? '
       OR strlen( input-external_id ) > 100 OR strlen( input-created_by ) > 12
       OR input-max_logs < 0 OR input-max_logs > 20 OR input-max_messages < 0 OR input-max_messages > 50
       OR valid_date( input-date_from ) IS INITIAL OR valid_date( input-date_to ) IS INITIAL. RETURN. ENDIF.
    lo = input-date_from. hi = input-date_to.
    IF hi < lo OR hi - lo >= 7. RETURN. ENDIF.
    obj = to_upper( input-object ). subobj = to_upper( input-subobject ).
    IF input-log_number IS NOT INITIAL.
      IF strlen( input-log_number ) <> 20 OR input-log_number CN '0123456789'. RETURN. ENDIF.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = input-log_number ) TO num.
    ENDIF.
    IF input-external_id IS NOT INITIAL. APPEND VALUE #( sign = 'I' option = 'EQ' low = input-external_id ) TO ext. ENDIF.
    IF input-created_by IS NOT INITIAL. APPEND VALUE #( sign = 'I' option = 'EQ' low = to_upper( input-created_by ) ) TO usr. ENDIF.
    CLEAR result.
    IF can_display( obj = obj subobj = subobj ) IS INITIAL. result-status = 'NO_AUTHORITY'. RETURN. ENDIF.
    DATA(log_limit) = input-max_logs. IF log_limit = 0. log_limit = 5. ENDIF.
    DATA(msg_limit) = input-max_messages. IF msg_limit = 0. msg_limit = 20. ENDIF.
    " 只在当前客户端取有界候选，第 201 条仅用来判断是否耗尽扫描预算。
    TRY.
        SELECT * INTO TABLE headers UP TO 201 ROWS FROM balhdr WHERE object = obj AND subobject = subobj
          AND aldate BETWEEN lo AND hi AND extnumber IN ext AND aluser IN usr AND lognumber IN num
          ORDER BY aldate DESCENDING altime DESCENDING lognumber DESCENDING.
      CATCH cx_sy_open_sql_db.
        result-status = 'READ_FAILURE'. result-more_logs = 'UNKNOWN'.
        result-message = 'Application log search failed. No conclusion about matching logs is possible.'.
        RETURN.
    ENDTRY.
    result = collect( headers = headers log_limit = log_limit msg_limit = msg_limit ).
  ENDMETHOD.

  METHOD collect.
    DATA: entry TYPE ty_log, state TYPE string, remaining TYPE i VALUE 100, failed TYPE abap_bool.
    result-status = 'OK'. result-more_logs = 'NO'.
    LOOP AT headers INTO DATA(header).
      IF sy-tabix > 200. result-status = 'PARTIAL'. result-more_logs = 'UNKNOWN'. EXIT. ENDIF.
      DATA probe TYPE abap_bool.
      probe = boolc( lines( result-logs ) >= log_limit ).
      read_candidate( EXPORTING header = header limit = nmin( val1 = remaining val2 = msg_limit ) probe_only = probe
                      IMPORTING state = state entry = entry ).
      CASE state.
        WHEN 'VISIBLE'.
          IF probe = abap_true. result-more_logs = 'YES'. EXIT. ENDIF.
          remaining = remaining - lines( entry-messages ). APPEND entry TO result-logs.
          IF entry-message_status <> 'COMPLETE'. result-status = 'PARTIAL'. ENDIF.
          IF entry-message_status = 'READ_FAILURE'. failed = abap_true. ENDIF.
        WHEN 'UNAVAILABLE'.
          failed = abap_true.
          result-status = 'PARTIAL'. result-more_logs = 'UNKNOWN'.
      ENDCASE.
    ENDLOOP.
    IF failed = abap_true.
      IF result-logs IS INITIAL.
        result-status = 'READ_FAILURE'.
        result-message = 'Application logs could not be read. Do not infer that no logs matched.'.
      ELSE.
        result-message = 'Some application logs or messages could not be read. The returned records are incomplete.'.
      ENDIF.
    ELSEIF result-logs IS INITIAL AND result-status = 'OK'.
      result-status = 'NOT_FOUND'.
    ENDIF.
  ENDMETHOD.
ENDCLASS.
