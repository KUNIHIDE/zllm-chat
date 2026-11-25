CLASS zcl_ai_syntax_check DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             object_type TYPE string, object_name TYPE string, package_name TYPE string,
             main_program TYPE string, max_messages TYPE i,
           END OF ty_input,
           BEGIN OF ty_diagnostic,
             severity TYPE string, text TYPE string, physical_include TYPE string,
             line TYPE i, column TYPE i, location_status TYPE string,
             read_source_args TYPE zcl_ai_repository=>ty_source_target,
           END OF ty_diagnostic,
           ty_diagnostics TYPE STANDARD TABLE OF ty_diagnostic WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string, message TYPE string, check_scope TYPE string,
             checked_object_type TYPE string, checked_object_name TYPE string, main_program TYPE string,
             source_version TYPE string, root TYPE zcl_ai_repository=>ty_object_info,
             candidates TYPE string_table, diagnostics TYPE ty_diagnostics, processed TYPE abap_bool,
             error_count TYPE i, warning_count TYPE i, info_count TYPE i, total_messages TYPE i, truncated TYPE abap_bool,
           END OF ty_result.
    METHODS check_syntax IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
  PRIVATE SECTION.
    DATA repo TYPE REF TO zcl_ai_repository.
    DATA scope_package TYPE string.
    DATA root TYPE zcl_ai_repository=>ty_object_info.
    DATA current_master TYPE progname.
    DATA checked_class TYPE string.
    TYPES: BEGIN OF ty_location,
             kind TYPE string, name TYPE string, visible TYPE abap_bool, last_line TYPE i,
           END OF ty_location.
    DATA locations TYPE HASHED TABLE OF ty_location WITH UNIQUE KEY kind name.
    METHODS choose_context IMPORTING suggested TYPE string CHANGING result TYPE ty_result.
    METHODS context_info IMPORTING name TYPE progname RETURNING VALUE(info) TYPE zcl_ai_repository=>ty_object_info.
    METHODS mixed_versions RETURNING VALUE(found) TYPE abap_bool.
    METHODS object_uri IMPORTING kind TYPE string name TYPE string RETURNING VALUE(uri) TYPE string.
    METHODS bind_diagnostic IMPORTING uri TYPE string CHANGING diagnostic TYPE ty_diagnostic.
    METHODS locate IMPORTING kind TYPE string name TYPE string RETURNING VALUE(location) TYPE ty_location.
    CONSTANTS check_ns TYPE string VALUE 'http://www.sap.com/adt/checkrun'.
    METHODS execute_check IMPORTING uri TYPE string source_uri TYPE string limit TYPE i overlay TYPE string OPTIONAL
                                    overlay_is_active TYPE abap_bool DEFAULT abap_false
                          CHANGING result TYPE ty_result.
    METHODS parse_report IMPORTING xml TYPE xstring expected_uri TYPE string limit TYPE i in_memory TYPE abap_bool
                         CHANGING result TYPE ty_result.
ENDCLASS.

CLASS zcl_ai_syntax_check IMPLEMENTATION.
  METHOD check_syntax.
    CLEAR: root, current_master, checked_class, locations.
    repo = NEW #( ).
    DATA(kind) = to_upper( condense( input-object_type ) ).
    scope_package = to_upper( condense( input-package_name ) ).
    DATA(suggested) = to_upper( condense( input-main_program ) ).
    DATA(limit) = input-max_messages.
    IF limit = 0. limit = 20. ENDIF.
    result-status = 'INVALID_INPUT'.
    IF kind <> 'PROG' AND kind <> 'INCL' AND kind <> 'CLAS' AND kind <> 'METH'.
      result-message = 'Choose PROG, INCL, CLAS or METH.'. RETURN.
    ENDIF.
    IF limit < 1 OR limit > 50 OR strlen( suggested ) > 40 OR suggested CA '*+?% ' OR
       ( suggested IS NOT INITIAL AND kind <> 'INCL' ).
      result-message = 'Use 1..50 messages and supply an exact main_program only for an Include.'. RETURN.
    ENDIF.
    DATA(found) = repo->get_object_info( VALUE #( object_type = kind object_name = input-object_name
                                                  package_name = scope_package ) ).
    IF found-status <> 'OK'. result-status = found-status. result-message = found-message. RETURN. ENDIF.
    root = found-objects[ 1 ]. result-root = root.
    IF root-source_status <> 'READABLE'.
      result-status = root-source_status. result-message = 'No visible active implementation to check.'. RETURN.
    ENDIF.
    CLEAR result-status.
    choose_context( EXPORTING suggested = suggested CHANGING result = result ).
    IF result-status IS NOT INITIAL. RETURN. ENDIF.
    result-main_program = current_master.
    " 与引用和调用层级工具一致，无法证明整个编译上下文纯活动时不报告语法结论。
    IF mixed_versions( ) = abap_true.
      result-status = 'VERSION_UNCONFIRMED'. result-message = 'The active version of the compiler context cannot be established.'.
      RETURN.
    ENDIF.
    DATA(uri) = object_uri( kind = result-checked_object_type name = result-checked_object_name ).
    DATA(source_uri) = uri && '/source/main'.
    IF result-check_scope = 'MAIN_PROGRAM'.
      DATA(include_uri) = object_uri( kind = 'INCL' name = root-object_name ).
      source_uri = include_uri && '/source/main'.
      uri = include_uri && '?context=' && cl_http_utility=>escape_url( uri ).
    ENDIF.
    IF result-check_scope = 'PROGRAM'.
      " ED1 中裸 active 请求会落到同名草稿。显式提交活动文本，空源或超限绝不退回裸检查。
      DATA active_lines TYPE seop_source_string.
      READ REPORT current_master INTO active_lines STATE 'A'.
      IF sy-subrc <> 0 OR active_lines IS INITIAL.
        result-status = 'SOURCE_UNAVAILABLE'. result-message = 'Active report source is unavailable.'. RETURN.
      ENDIF.
      IF lines( active_lines ) > 50000.
        result-status = 'SOURCE_LIMIT'. result-message = 'Report exceeds the active source check limit.'. RETURN.
      ENDIF.
      DATA(active_text) = concat_lines_of( table = active_lines sep = cl_abap_char_utilities=>newline ).
      IF active_text IS INITIAL OR strlen( active_text ) > 2000000.
        result-status = 'SOURCE_LIMIT'. result-message = 'Active source is empty or exceeds the input limit.'. RETURN.
      ENDIF.
      execute_check( EXPORTING uri = uri source_uri = source_uri limit = limit
                               overlay = active_text overlay_is_active = abap_true CHANGING result = result ).
    ELSE.
      execute_check( EXPORTING uri = uri source_uri = source_uri limit = limit CHANGING result = result ).
    ENDIF.
    IF result-processed = abap_true.
      IF mixed_versions( ) = abap_true.
        CLEAR: result-processed, result-diagnostics, result-total_messages, result-error_count,
               result-warning_count, result-info_count, result-truncated.
        result-status = 'VERSION_UNCONFIRMED'. result-message = 'The compiler context changed during the check.'.
      ELSE.
        result-source_version = 'ACTIVE'.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD context_info.
    " 候选主程序也必须能独立通过对象、包和当前用户的显示权限校验。
    DATA(resolved) = repo->get_object_info( VALUE #( object_type = 'PROG' object_name = CONV #( name )
                                                      package_name = scope_package ) ).
    IF resolved-status = 'OK'. info = resolved-objects[ 1 ]. ENDIF.
  ENDMETHOD.

  METHOD choose_context.
    DATA candidate TYPE zcl_ai_repository=>ty_object_info.
    IF root-object_type = 'INCL' AND root-owner_type <> 'CLAS'.
      DATA: masters TYPE STANDARD TABLE OF progname WITH EMPTY KEY, physical TYPE progname, supplied TYPE progname.
      physical = root-physical_include. supplied = suggested.
      IF supplied IS NOT INITIAL.
        SELECT DISTINCT master INTO TABLE masters FROM d010inc WHERE include = physical AND master = supplied.
      ELSE.
        " 精确主程序可直接核实；自动选择时避免在共享 Include 上逐个扫描全库。
        SELECT DISTINCT master INTO TABLE masters UP TO 129 ROWS FROM d010inc WHERE include = physical ORDER BY master.
      ENDIF.
      LOOP AT masters INTO DATA(master) TO 128.
        DATA(visible) = context_info( master ).
        IF visible-source_status <> 'READABLE'. CONTINUE. ENDIF.
        APPEND CONV string( master ) TO result-candidates.
        candidate = visible.
      ENDLOOP.
      IF lines( result-candidates ) > 1.
        result-status = 'AMBIGUOUS_CONTEXT'. result-message = 'Supply an exact visible main_program for this shared Include.'. RETURN.
      ELSEIF lines( masters ) > 128.
        " 只按可见候选判断歧义。扫描达到上限时不能宣布仅有一个，也不推测其他主程序。
        result-status = 'CONTEXT_UNAVAILABLE'. result-message = 'Supply an exact main_program to verify this context.'. RETURN.
      ELSEIF result-candidates IS INITIAL.
        result-status = 'CONTEXT_UNAVAILABLE'. result-message = 'No visible active main program in the requested scope.'. RETURN.
      ENDIF.
      CLEAR result-candidates.
      result-check_scope = 'MAIN_PROGRAM'.
    ELSEIF root-owner_type = 'CLAS'.
      candidate = root.
      result-check_scope = 'CLASS'.
    ELSE.
      candidate = root.
      result-check_scope = 'PROGRAM'.
    ENDIF.
    IF candidate-owner_type = 'CLAS'.
      checked_class = candidate-owner_name.
      current_master = cl_oo_classname_service=>get_classpool_name( CONV #( checked_class ) ).
      result-check_scope = 'CLASS'. result-checked_object_type = 'CLAS'. result-checked_object_name = checked_class.
    ELSE.
      current_master = candidate-object_name.
      result-checked_object_type = 'PROG'. result-checked_object_name = candidate-object_name.
    ENDIF.
    IF ( suggested IS NOT INITIAL AND suggested <> current_master ) OR
       current_master IS INITIAL OR zcl_ai_repository=>may_read_program( current_master ) <> abap_true.
      CLEAR: result-checked_object_type, result-checked_object_name, result-check_scope.
      result-status = 'CONTEXT_UNAVAILABLE'. result-message = 'The main program is unavailable in this context.'.
    ENDIF.
  ENDMETHOD.

  METHOD mixed_versions.
    DATA inactive TYPE progname.
    " 根报表的活动全文由调用方显式提交，其自身草稿不参与检查。其他编译单元仍由 SAP 展开。
    IF root-object_type <> 'PROG' OR checked_class IS NOT INITIAL.
      SELECT SINGLE progname INTO inactive FROM reposrc WHERE progname = current_master AND r3state = 'I'.
    ENDIF.
    IF inactive IS INITIAL.
      SELECT SINGLE r~progname INTO inactive FROM d010inc AS i INNER JOIN reposrc AS r
        ON r~progname = i~include WHERE i~master = current_master AND r~r3state = 'I'.
    ENDIF.
    IF inactive IS INITIAL AND root-object_type <> 'PROG' AND root-physical_include IS NOT INITIAL.
      SELECT SINGLE progname INTO inactive FROM reposrc WHERE progname = root-physical_include AND r3state = 'I'.
    ENDIF.
    found = boolc( inactive IS NOT INITIAL ).
    IF found = abap_true OR checked_class IS INITIAL. RETURN. ENDIF.
    " 新增方法可能尚未进入活动 Include 索引；类定义和可见性分区的草稿也影响整类检查。
    DATA marker TYPE dwinactiv-object.
    SELECT SINGLE object INTO marker FROM dwinactiv WHERE obj_name = checked_class
      AND ( object = 'CLAS' OR object = 'CLSD' OR object = 'CPUB' OR object = 'CPRO' OR object = 'CPRI' ).
    IF sy-subrc = 0. found = abap_true. RETURN. ENDIF.
    DATA(prefix_len) = strlen( current_master ) - 2.
    IF prefix_len <= 0. found = abap_true. RETURN. ENDIF.
    DATA(pattern) = substring( val = current_master len = prefix_len ).
    REPLACE ALL OCCURRENCES OF '_' IN pattern WITH '#_'.
    pattern = pattern && 'C%'.
    SELECT SINGLE object INTO marker FROM dwinactiv WHERE obj_name LIKE pattern ESCAPE '#'
      AND ( object = 'METH' OR object = 'CINC' OR object = 'REPS' ).
    found = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD object_uri.
    DATA(segment) = cl_http_utility=>escape_url( to_lower( name ) ).
    CASE kind.
      WHEN 'CLAS'. uri = '/sap/bc/adt/oo/classes/' && segment.
      WHEN 'PROG'. uri = '/sap/bc/adt/programs/programs/' && segment.
      WHEN 'INCL'. uri = '/sap/bc/adt/programs/includes/' && segment.
    ENDCASE.
  ENDMETHOD.

  METHOD locate.
    READ TABLE locations INTO location WITH TABLE KEY kind = kind name = name.
    IF sy-subrc = 0. RETURN. ENDIF.
    location-kind = kind. location-name = name.
    DATA prog TYPE progname.
    prog = name.
    IF name IS NOT INITIAL AND prog = name.
      DATA(context_member) = abap_false.
      IF prog = current_master OR prog = root-physical_include.
        context_member = abap_true.
      ELSE.
        DATA member TYPE progname.
        SELECT SINGLE include INTO member FROM d010inc WHERE master = current_master AND include = prog.
        context_member = boolc( sy-subrc = 0 ).
      ENDIF.
      IF context_member = abap_true.
        DATA(visible) = repo->get_object_info( VALUE #( object_type = kind object_name = name package_name = scope_package ) ).
        IF visible-status = 'OK' AND visible-objects[ 1 ]-source_status = 'READABLE'.
          DATA source TYPE seop_source_string.
          READ REPORT prog INTO source STATE 'A'.
          IF sy-subrc = 0. location-visible = abap_true. location-last_line = lines( source ). ENDIF.
        ENDIF.
      ENDIF.
    ENDIF.
    INSERT location INTO TABLE locations.
  ENDMETHOD.

  METHOD bind_diagnostic.
    " 类的 ADT 合并编辑器坐标与 CM 物理 Include 坐标不同。只有后者能交给 READ_SOURCE。
    DATA: path TYPE string, fragment TYPE string, resource TYPE string, ignored TYPE string,
          name TYPE string, kind TYPE string, row_text TYPE string, col_text TYPE string.
    SPLIT uri AT '#' INTO path fragment.
    SPLIT path AT '?' INTO resource ignored.
    IF checked_class IS NOT INITIAL.
      DATA(class_uri) = object_uri( kind = 'CLAS' name = checked_class ).
      IF resource = class_uri OR resource = class_uri && '/source/main'.
        diagnostic-location_status = 'CLASS_DOCUMENT'. RETURN.
      ENDIF.
    ENDIF.
    FIND REGEX '^/sap/bc/adt/programs/(programs|includes)/([^/]+)/source/main$' IN resource
      SUBMATCHES kind name.
    IF sy-subrc = 0.
      IF kind = 'programs'. kind = 'PROG'. ELSE. kind = 'INCL'. ENDIF.
      name = to_upper( cl_http_utility=>unescape_url( name ) ).
      DATA(location) = locate( kind = kind name = name ).
      IF location-visible = abap_true.
        diagnostic-physical_include = name. diagnostic-location_status = 'POSITION_UNAVAILABLE'.
        FIND REGEX '^start=([0-9]+),([0-9]+)($|;|&)' IN fragment SUBMATCHES row_text col_text.
        IF sy-subrc <> 0 OR strlen( row_text ) > 8 OR strlen( col_text ) > 8. RETURN. ENDIF.
        DATA(line) = CONV i( row_text ).
        IF line < 1 OR line > location-last_line. RETURN. ENDIF.
        diagnostic-line = line. diagnostic-column = CONV i( col_text ) + 1.
        diagnostic-location_status = 'PHYSICAL'.
        diagnostic-read_source_args = VALUE #( object_type = kind object_name = name start_line = line end_line = line max_lines = 1 ).
        RETURN.
      ENDIF.
    ENDIF.
    " 错误消息可能含有跨包或无权限源码的名字和片段。只保留严重度。
    diagnostic-location_status = 'UNAVAILABLE'.
    diagnostic-text = 'A diagnostic was reported outside the verified source location.'.
  ENDMETHOD.
  METHOD execute_check.
    " URI 始终由通过对象和编译上下文校验的后端代码构造；模型不能指定端点或传入源码。
    DATA: request TYPE sadt_rest_request, response TYPE sadt_rest_response, artifact TYPE string.
    DATA(memory_check) = abap_false.
    result-status = 'NOT_PROCESSED'.
    TRY.
        IF overlay IS SUPPLIED.
          " 生产检查传活动仓库原文；仅测试用的临时样例没有对应的活动回读位置。
          memory_check = boolc( overlay_is_active = abap_false ).
          DATA(encoded) = cl_http_utility=>encode_x_base64( cl_abap_codepage=>convert_to( overlay ) ).
          " SP03 的检查器对 artifact 类型做精确匹配；源码字节已按 UTF-8 编码。
          artifact = '<chkrun:artifacts><chkrun:artifact chkrun:contentType="text/plain" chkrun:uri="'
            && escape( val = source_uri format = cl_abap_format=>e_xml_attr )
            && '"><chkrun:content>' && encoded && '</chkrun:content></chkrun:artifact></chkrun:artifacts>'.
        ENDIF.
        DATA(body) = '<chkrun:checkObjectList xmlns:chkrun="' && check_ns
          && '" xmlns:adtcore="http://www.sap.com/adt/core"><chkrun:checkObject adtcore:uri="'
          && escape( val = uri format = cl_abap_format=>e_xml_attr ) && '" chkrun:version="active">'
          && artifact && '</chkrun:checkObject></chkrun:checkObjectList>'.
        request-request_line-method = 'POST'.
        request-request_line-version = 'HTTP/1.1'.
        request-request_line-uri = '/sap/bc/adt/checkruns?reporters=abapCheckRun'.
        APPEND VALUE #( name = 'Content-Type' value = 'application/xml' ) TO request-header_fields.
        APPEND VALUE #( name = 'Accept' value = 'application/*' ) TO request-header_fields.
        request-message_body = cl_abap_codepage=>convert_to( body ).
        " 沿用会话用户的开发和 ADT 资源授权。
        CALL FUNCTION 'SADT_REST_RFC_ENDPOINT'
          EXPORTING request = request IMPORTING response = response
          EXCEPTIONS OTHERS = 1.
        IF sy-subrc <> 0.
          result-message = 'The SAP syntax check service did not return a response.'. RETURN.
        ENDIF.
        " ED1 的 HTTP 状态字段带空格，即使返回 200 也必须先正规化。
        DATA(http_status) = condense( response-status_line-status_code ).
        CASE http_status.
          WHEN '200'.
            parse_report( EXPORTING xml = response-message_body expected_uri = uri limit = limit in_memory = memory_check
                          CHANGING result = result ).
          WHEN '401' OR '403'.
            result-status = 'NO_AUTHORITY'. result-message = 'Syntax check access denied.'.
          WHEN OTHERS.
            result-message = |SAP syntax check returned HTTP { response-status_line-status_code }.|.
        ENDCASE.
      CATCH cx_root.
        result-status = 'NOT_PROCESSED'. result-message = 'Unable to process the SAP syntax check response.'.
        CLEAR: result-processed, result-diagnostics, result-total_messages, result-truncated,
               result-error_count, result-warning_count, result-info_count.
    ENDTRY.
  ENDMETHOD.

  METHOD parse_report.
    " HTTP 200 仅表明请求成功。校验命名空间、报告来源和处理状态后才能判断检查结果。
    result-status = 'NOT_PROCESSED'.
    result-message = 'No completed ABAP syntax report for this object.'.
    DATA(ixml) = cl_ixml=>create( ).
    DATA(factory) = ixml->create_stream_factory( ).
    DATA(doc) = ixml->create_document( ).
    DATA(parser) = ixml->create_parser( stream_factory = factory istream = factory->create_istream_xstring( xml ) document = doc ).
    IF parser->parse( ) <> 0. RETURN. ENDIF.
    DATA(top) = doc->get_root_element( ).
    IF top IS NOT BOUND OR top->get_namespace_uri( ) <> check_ns OR top->get_name( ) <> 'checkRunReports'. RETURN. ENDIF.
    DATA(reports) = top->get_elements_by_tag_name_ns( name = 'checkReport' uri = check_ns depth = 1 ).
    IF reports->get_length( ) <> 1. RETURN. ENDIF.
    DATA report TYPE REF TO if_ixml_element.
    report ?= reports->get_item( 0 ).
    IF report->get_attribute_ns( name = 'reporter' uri = check_ns ) <> 'abapCheckRun' OR
       report->get_attribute_ns( name = 'status' uri = check_ns ) <> 'processed'. RETURN. ENDIF.
    DATA(trigger) = report->get_attribute_ns( name = 'triggeringUri' uri = check_ns ).
    IF to_upper( cl_http_utility=>unescape_url( trigger ) ) <> to_upper( cl_http_utility=>unescape_url( expected_uri ) ). RETURN. ENDIF.
    DATA(messages) = report->get_elements_by_tag_name_ns( name = 'checkMessage' uri = check_ns ).
    DATA unknown TYPE abap_bool.
    DO messages->get_length( ) TIMES.
      DATA message_node TYPE REF TO if_ixml_element.
      message_node ?= messages->get_item( sy-index - 1 ).
      DATA(severity) = to_upper( message_node->get_attribute_ns( name = 'type' uri = check_ns ) ).
      CASE severity.
        WHEN 'E' OR 'A' OR 'X'. ADD 1 TO result-error_count.
        WHEN 'W'. ADD 1 TO result-warning_count.
        WHEN 'I' OR 'S' OR 'N'. ADD 1 TO result-info_count.
        WHEN OTHERS. unknown = abap_true.
      ENDCASE.
      ADD 1 TO result-total_messages.
      IF lines( result-diagnostics ) >= limit. result-truncated = abap_true. CONTINUE. ENDIF.
      DATA(diag) = VALUE ty_diagnostic( severity = severity text = message_node->get_attribute_ns( name = 'shortText' uri = check_ns ) ).
      bind_diagnostic( EXPORTING uri = message_node->get_attribute_ns( name = 'uri' uri = check_ns ) CHANGING diagnostic = diag ).
      IF in_memory = abap_true.
        CLEAR diag-read_source_args.
        IF diag-line > 0. diag-location_status = 'IN_MEMORY'. ENDIF.
      ENDIF.
      APPEND diag TO result-diagnostics.
    ENDDO.
    IF unknown = abap_true.
      result-message = 'SAP returned a diagnostic severity that the tool could not classify.'. RETURN.
    ENDIF.
    result-processed = abap_true.
    IF result-error_count > 0. result-status = 'SYNTAX_ERROR'.
    ELSEIF result-warning_count > 0. result-status = 'WARNINGS'.
    ELSE. result-status = 'PASS'. ENDIF.
    CLEAR result-message.
  ENDMETHOD.
ENDCLASS.

