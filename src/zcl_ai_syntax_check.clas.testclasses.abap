CLASS ltc_check_protocol DEFINITION DEFERRED.
CLASS zcl_ai_syntax_check DEFINITION LOCAL FRIENDS ltc_check_protocol.

CLASS ltc_check_protocol DEFINITION FINAL FOR TESTING DURATION MEDIUM RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    CONSTANTS sample TYPE progname VALUE 'ZTEST_AI_SQL_CONTEXT'.
    CONSTANTS uri TYPE string VALUE '/sap/bc/adt/programs/programs/ztest_ai_sql_context'.
    DATA service TYPE REF TO zcl_ai_syntax_check.
    METHODS setup.
    METHODS response IMPORTING state TYPE string DEFAULT 'processed' reporter TYPE string DEFAULT 'abapCheckRun'
                               trigger TYPE string DEFAULT uri messages TYPE string OPTIONAL
                     RETURNING VALUE(xml) TYPE xstring.
    METHODS parse IMPORTING xml TYPE xstring limit TYPE i DEFAULT 20
                  RETURNING VALUE(r) TYPE zcl_ai_syntax_check=>ty_result.
    METHODS real_unsaved_error FOR TESTING.
    METHODS unprocessed_response FOR TESTING.
    METHODS truncation_keeps_verdict FOR TESTING.
    METHODS class_document FOR TESTING.
    METHODS hidden_diagnostic FOR TESTING.
    METHODS invalid_position FOR TESTING.
ENDCLASS.

CLASS ltc_check_protocol IMPLEMENTATION.
  METHOD setup.
    service = NEW #( ).
    service->repo = NEW #( ).
    service->scope_package = 'Z001'.
    service->current_master = sample.
    service->root-object_type = 'PROG'. service->root-object_name = sample.
  ENDMETHOD.

  METHOD response.
    DATA(body) = '<c:checkRunReports xmlns:c="http://www.sap.com/adt/checkrun">'
      && '<c:checkReport c:reporter="' && reporter && '" c:status="' && state
      && '" c:triggeringUri="' && trigger && '"><c:checkMessageList>' && messages
      && '</c:checkMessageList></c:checkReport></c:checkRunReports>'.
    xml = cl_abap_codepage=>convert_to( body ).
  ENDMETHOD.

  METHOD parse.
    service->parse_report( EXPORTING xml = xml expected_uri = uri limit = limit in_memory = abap_false CHANGING result = r ).
  ENDMETHOD.

  METHOD real_unsaved_error.
    DATA: active_before TYPE seop_source_string, active_after TYPE seop_source_string,
          draft_before TYPE seop_source_string, draft_after TYPE seop_source_string,
          r TYPE zcl_ai_syntax_check=>ty_result.
    READ REPORT sample INTO active_before STATE 'A'.
    cl_abap_unit_assert=>assert_subrc( ).
    READ REPORT sample INTO draft_before STATE 'I'.
    DATA(draft_rc) = sy-subrc.
    " 只把三行样例提交给 SAP 检查器，既不落库也不让模型取得内存文本的活动源码链接。
    DATA(nl) = cl_abap_char_utilities=>newline.
    DATA(text) = 'REPORT ztest_ai_sql_context.' && nl && 'DATA sample_value TYPE i.' && nl && 'SYNTAX_CHECK_FIXTURE_INVALID.'.
    service->execute_check( EXPORTING uri = uri source_uri = uri && '/source/main' limit = 10 overlay = text CHANGING result = r ).
    READ REPORT sample INTO active_after STATE 'A'.
    cl_abap_unit_assert=>assert_subrc( ).
    READ REPORT sample INTO draft_after STATE 'I'.
    DATA(after_rc) = sy-subrc.
    cl_abap_unit_assert=>assert_equals( act = after_rc exp = draft_rc ).
    cl_abap_unit_assert=>assert_equals( act = draft_after exp = draft_before ).
    cl_abap_unit_assert=>assert_equals( act = active_after exp = active_before ).
    cl_abap_unit_assert=>assert_true( act = r-processed msg = r-message ).
    cl_abap_unit_assert=>assert_equals( act = r-status exp = 'SYNTAX_ERROR' msg = r-message ).
    cl_abap_unit_assert=>assert_true( boolc( r-error_count > 0 ) ).
    READ TABLE r-diagnostics INTO DATA(diag) WITH KEY severity = 'E' line = 3.
    cl_abap_unit_assert=>assert_subrc( msg = '未返回第 3 行的编译器错误' ).
    cl_abap_unit_assert=>assert_equals( act = diag-column exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = diag-location_status exp = 'IN_MEMORY' ).
    cl_abap_unit_assert=>assert_initial( diag-read_source_args ).
  ENDMETHOD.

  METHOD unprocessed_response.
    " HTTP 成功不代表执行了语法检查；不可把空消息、其他检查器或其他对象算作 PASS。
    DATA cases TYPE STANDARD TABLE OF xstring WITH EMPTY KEY.
    APPEND response( state = 'notProcessed' ) TO cases.
    APPEND response( reporter = 'otherReporter' ) TO cases.
    APPEND response( trigger = '/sap/bc/adt/programs/programs/zllm_chat' ) TO cases.
    APPEND cl_abap_codepage=>convert_to( '<broken' ) TO cases.
    LOOP AT cases INTO DATA(xml).
      DATA(r) = parse( xml ).
      cl_abap_unit_assert=>assert_equals( act = r-status exp = 'NOT_PROCESSED' ).
      cl_abap_unit_assert=>assert_false( r-processed ).
      cl_abap_unit_assert=>assert_initial( r-diagnostics ).
    ENDLOOP.
  ENDMETHOD.

  METHOD truncation_keeps_verdict.
    DATA(at_line) = uri && '/source/main#start=1,0'.
    DATA(messages) = '<c:checkMessage c:type="W" c:shortText="first" c:uri="' && at_line && '"/>'
      && '<c:checkMessage c:type="E" c:shortText="second" c:uri="' && at_line && '"/>'.
    DATA(r) = parse( xml = response( messages = messages ) limit = 1 ).
    cl_abap_unit_assert=>assert_equals( act = r-status exp = 'SYNTAX_ERROR' ).
    cl_abap_unit_assert=>assert_equals( act = r-warning_count exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = r-error_count exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = r-total_messages exp = 2 ).
    cl_abap_unit_assert=>assert_equals( act = lines( r-diagnostics ) exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = r-diagnostics[ 1 ]-severity exp = 'W' ).
    cl_abap_unit_assert=>assert_true( r-truncated ).
  ENDMETHOD.

  METHOD class_document.
    service->checked_class = 'ZCL_AI_SQL_CONTEXT'.
    DATA(diag) = VALUE zcl_ai_syntax_check=>ty_diagnostic( severity = 'E' text = 'class syntax' ).
    service->bind_diagnostic( EXPORTING uri = '/sap/bc/adt/oo/classes/zcl_ai_sql_context/source/main#start=17,5'
                              CHANGING diagnostic = diag ).
    cl_abap_unit_assert=>assert_equals( act = diag-location_status exp = 'CLASS_DOCUMENT' ).
    cl_abap_unit_assert=>assert_initial( diag-physical_include ).
    cl_abap_unit_assert=>assert_initial( diag-line ).
    cl_abap_unit_assert=>assert_initial( diag-read_source_args ).
  ENDMETHOD.

  METHOD hidden_diagnostic.
    " 当 SAP 在另一个对象的上下文里给出错误时，不返回其内部名称、片段或导航链接。
    DATA(diag) = VALUE zcl_ai_syntax_check=>ty_diagnostic( severity = 'E' text = 'hidden fixture details' ).
    service->bind_diagnostic( EXPORTING uri = '/sap/bc/adt/programs/programs/zygy_fun002/source/main#start=1,0'
                              CHANGING diagnostic = diag ).
    cl_abap_unit_assert=>assert_equals( act = diag-location_status exp = 'UNAVAILABLE' ).
    cl_abap_unit_assert=>assert_false( boolc( diag-text CS 'hidden fixture details' ) ).
    cl_abap_unit_assert=>assert_equals( act = diag-severity exp = 'E' ).
    cl_abap_unit_assert=>assert_initial( diag-physical_include ).
    cl_abap_unit_assert=>assert_initial( diag-read_source_args ).
  ENDMETHOD.

  METHOD invalid_position.
    DATA(diag) = VALUE zcl_ai_syntax_check=>ty_diagnostic( severity = 'W' ).
    service->bind_diagnostic( EXPORTING uri = uri && '/source/main#start=990000,8' CHANGING diagnostic = diag ).
    cl_abap_unit_assert=>assert_equals( act = diag-physical_include exp = sample ).
    cl_abap_unit_assert=>assert_equals( act = diag-location_status exp = 'POSITION_UNAVAILABLE' ).
    cl_abap_unit_assert=>assert_initial( diag-line ).
    cl_abap_unit_assert=>assert_initial( diag-read_source_args ).
  ENDMETHOD.
ENDCLASS.
