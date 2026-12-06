CLASS zcl_ai_adt_reader DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_reply,
             status TYPE string,
             http_status TYPE string,
             body TYPE xstring,
           END OF ty_reply,
           BEGIN OF ty_reference,
             name TYPE string,
             adt_type TYPE string,
           END OF ty_reference,
           BEGIN OF ty_references,
             status TYPE string,
             limited TYPE abap_bool,
             items TYPE STANDARD TABLE OF ty_reference WITH EMPTY KEY,
           END OF ty_references,
           BEGIN OF ty_component,
             name TYPE string,
             kind TYPE string,
             visibility TYPE string,
             level TYPE string,
             adt_type TYPE string,
           END OF ty_component,
           ty_components TYPE STANDARD TABLE OF ty_component WITH EMPTY KEY,
           BEGIN OF ty_structure,
             status TYPE string,
             limited TYPE abap_bool,
             components TYPE ty_components,
           END OF ty_structure,
           BEGIN OF ty_include_context,
             status TYPE string,
             indexed_count TYPE i,
           END OF ty_include_context,
           BEGIN OF ty_source_page,
             status TYPE string,
             start_line TYPE i,
             end_line TYPE i,
             next_start_line TYPE i,
             total_lines TYPE i,
             source TYPE string,
           END OF ty_source_page,
           BEGIN OF ty_message_text,
             status TYPE string,
             short_text TYPE string,
           END OF ty_message_text.
    CLASS-METHODS search_objects IMPORTING query TYPE string kind TYPE string
      RETURNING VALUE(result) TYPE ty_references.
    CLASS-METHODS check_syntax IMPORTING body TYPE string RETURNING VALUE(reply) TYPE ty_reply.
    CLASS-METHODS read_structure IMPORTING name TYPE string kind TYPE string RETURNING VALUE(result) TYPE ty_structure.
    CLASS-METHODS read_include_context IMPORTING name TYPE string RETURNING VALUE(result) TYPE ty_include_context.
    CLASS-METHODS read_active_source IMPORTING name TYPE string kind TYPE string start_line TYPE i max_lines TYPE i
      owner_name TYPE string OPTIONAL package_name TYPE string OPTIONAL RETURNING VALUE(result) TYPE ty_source_page.
    CLASS-METHODS read_message_text IMPORTING name TYPE string package_name TYPE string message_number TYPE string
      RETURNING VALUE(result) TYPE ty_message_text.
  PRIVATE SECTION.
    CONSTANTS gc_core TYPE string VALUE 'http://www.sap.com/adt/core'.
    CONSTANTS gc_limit TYPE i VALUE 20.
    CONSTANTS gc_component_limit TYPE i VALUE 40.
    CONSTANTS gc_abap_source TYPE string VALUE 'http://www.sap.com/adt/abapsource'.
    CONSTANTS gc_includes TYPE string VALUE 'http://www.sap.com/adt/programs/includes'.
    CONSTANTS gc_function_module TYPE string VALUE 'http://www.sap.com/adt/functions/fmodules'.
    CONSTANTS gc_message_class TYPE string VALUE 'http://www.sap.com/adt/MessageClass'.
    CLASS-METHODS request IMPORTING uri TYPE string method TYPE string DEFAULT 'GET' body TYPE string OPTIONAL
                                    accept TYPE string DEFAULT 'application/*'
      RETURNING VALUE(reply) TYPE ty_reply.
    CLASS-METHODS xml_root IMPORTING body TYPE xstring uri TYPE string name TYPE string max_bytes TYPE i DEFAULT 262144
      RETURNING VALUE(root) TYPE REF TO if_ixml_element.
ENDCLASS.

CLASS zcl_ai_adt_reader IMPLEMENTATION.
  METHOD request.
    DATA: request TYPE sadt_rest_request, response TYPE sadt_rest_response.
    request-request_line-method = method.
    request-request_line-version = 'HTTP/1.1'.
    request-request_line-uri = uri.
    APPEND VALUE #( name = 'Accept' value = accept ) TO request-header_fields.
    IF body IS SUPPLIED.
      APPEND VALUE #( name = 'Content-Type' value = 'application/xml' ) TO request-header_fields.
      request-message_body = cl_abap_codepage=>convert_to( body ).
    ENDIF.
    reply-status = 'ADT_UNAVAILABLE'.
    " 本地调用沿用当前 SAP 会话的身份和 ADT 资源授权。
    CALL FUNCTION 'SADT_REST_RFC_ENDPOINT' EXPORTING request = request IMPORTING response = response EXCEPTIONS OTHERS = 1.
    CHECK sy-subrc = 0.
    reply-http_status = condense( response-status_line-status_code ).
    CASE reply-http_status.
      WHEN '200'. reply-status = 'OK'. reply-body = response-message_body.
      WHEN '401' OR '403'. reply-status = 'NO_AUTHORITY'.
      WHEN '404' OR '405'. reply-status = 'ADT_UNSUPPORTED'.
    ENDCASE.
  ENDMETHOD.

  METHOD xml_root.
    CHECK body IS NOT INITIAL AND xstrlen( body ) <= max_bytes.
    TRY.
        CHECK to_upper( cl_abap_codepage=>convert_from( body ) ) NS '<!DOCTYPE'.
        DATA(ixml) = cl_ixml=>create( ).
        DATA(doc) = ixml->create_document( ).
        DATA(factory) = ixml->create_stream_factory( ).
        DATA(parser) = ixml->create_parser( stream_factory = factory document = doc
          istream = factory->create_istream_xstring( body ) ).
        CHECK parser->parse( ) = 0.
        DATA(element) = doc->get_root_element( ).
        CHECK element IS BOUND AND element->get_namespace_uri( ) = uri AND element->get_name( ) = name.
        root = element.
      CATCH cx_root.
        CLEAR root.
    ENDTRY.
  ENDMETHOD.

  METHOD search_objects.
    DATA(search_kind) = COND string( WHEN kind = 'INCL' THEN 'PROG' ELSE kind ).
    DATA(uri) = |/sap/bc/adt/repository/informationsystem/search?operation=quickSearch&maxResults={ gc_limit }&query=|
      && cl_http_utility=>escape_url( query ).
    IF search_kind IS NOT INITIAL. uri = uri && '&objectType=' && cl_http_utility=>escape_url( search_kind ). ENDIF.
    DATA(reply) = request( uri ).
    result-status = reply-status.
    CHECK result-status = 'OK'.
    DATA(root) = xml_root( body = reply-body uri = gc_core name = 'objectReferences' ).
    IF root IS NOT BOUND. result-status = 'ADT_INVALID_RESPONSE'. RETURN. ENDIF.
    DATA(refs) = root->get_elements_by_tag_name_ns( name = 'objectReference' uri = gc_core depth = 1 ).
    DATA(count) = refs->get_length( ).
    result-limited = boolc( count >= gc_limit ).
    DATA(fetch) = nmin( val1 = count val2 = gc_limit ).
    DO fetch TIMES.
      DATA hit TYPE REF TO if_ixml_element.
      hit ?= refs->get_item( sy-index - 1 ).
      CHECK hit IS BOUND.
      APPEND VALUE #( name = hit->get_attribute_ns( name = 'name' uri = gc_core )
                      adt_type = hit->get_attribute_ns( name = 'type' uri = gc_core ) ) TO result-items.
    ENDDO.
  ENDMETHOD.

  METHOD check_syntax.
    reply = request( uri = '/sap/bc/adt/checkruns?reporters=abapCheckRun' method = 'POST' body = body ).
  ENDMETHOD.

  METHOD read_structure.
    DATA expected_type TYPE string.
    DATA(path) = COND string( WHEN kind = 'CLAS' THEN 'classes' WHEN kind = 'INTF' THEN 'interfaces' ).
    IF path IS INITIAL. result-status = 'INVALID_INPUT'. RETURN. ENDIF.
    expected_type = COND #( WHEN kind = 'CLAS' THEN 'CLAS/OC' ELSE 'INTF/OI' ).
    DATA(segment) = cl_http_utility=>escape_url( to_lower( name ) ).
    DATA(reply) = request( |/sap/bc/adt/oo/{ path }/{ segment }/objectstructure?version=active&withShortDescriptions=true| ).
    result-status = reply-status.
    CHECK result-status = 'OK'.
    DATA(root) = xml_root( body = reply-body uri = gc_abap_source name = 'objectStructureElement' ).
    IF root IS NOT BOUND OR root->get_attribute_ns( name = 'name' uri = gc_core ) <> name
       OR root->get_attribute_ns( name = 'type' uri = gc_core ) <> expected_type.
      result-status = 'ADT_INVALID_RESPONSE'. RETURN.
    ENDIF.
    DATA(nodes) = root->get_elements_by_tag_name_ns( name = 'objectStructureElement' uri = gc_abap_source depth = 1 ).
    DATA(count) = nodes->get_length( ).
    result-limited = boolc( count > gc_component_limit ).
    DATA(fetch) = nmin( val1 = count val2 = gc_component_limit ).
    DO fetch TIMES.
      DATA node TYPE REF TO if_ixml_element.
      node ?= nodes->get_item( sy-index - 1 ).
      CHECK node IS BOUND.
      DATA(component) = VALUE ty_component(
        name = node->get_attribute_ns( name = 'name' uri = gc_core )
        adt_type = node->get_attribute_ns( name = 'type' uri = gc_core )
        visibility = node->get_attribute( name = 'visibility' )
        level = node->get_attribute( name = 'level' ) ).
      CHECK component-name IS NOT INITIAL.
      CASE component-adt_type.
        WHEN 'CLAS/OO' OR 'INTF/IO'. component-kind = 'METHOD'.
        WHEN 'CLAS/OA' OR 'INTF/IA'.
          component-kind = COND #( WHEN node->get_attribute( name = 'constant' ) = 'true' THEN 'CONSTANT' ELSE 'ATTRIBUTE' ).
        WHEN 'CLAS/OT' OR 'INTF/IT'. component-kind = 'TYPE'.
        WHEN 'CLAS/OR'. component-kind = 'INTERFACE'.
        WHEN OTHERS. component-kind = 'OTHER'.
      ENDCASE.
      APPEND component TO result-components.
    ENDDO.
  ENDMETHOD.

  METHOD read_include_context.
    DATA(segment) = cl_http_utility=>escape_url( to_lower( name ) ).
    DATA(reply) = request( |/sap/bc/adt/programs/includes/{ segment }?version=active| ).
    result-status = reply-status.
    CHECK result-status = 'OK'.
    DATA(root) = xml_root( body = reply-body uri = gc_includes name = 'abapInclude' ).
    IF root IS NOT BOUND OR root->get_attribute_ns( name = 'name' uri = gc_core ) <> name
       OR root->get_attribute_ns( name = 'version' uri = gc_core ) <> 'active'
       OR root->get_attribute_ns( name = 'type' uri = gc_core ) <> 'PROG/I'.
      result-status = 'ADT_INVALID_RESPONSE'. RETURN.
    ENDIF.
    " SP03 的 Include 元数据回报上下文数量，具体主程序由调用方核对系统索引。
    DATA(context_count) = root->get_attribute_ns( name = 'contextRefCount' uri = gc_includes ).
    IF context_count IS INITIAL OR strlen( context_count ) > 9 OR context_count CN '0123456789'.
      result-status = 'ADT_INVALID_RESPONSE'. RETURN.
    ENDIF.
    result-indexed_count = context_count.
  ENDMETHOD.

  METHOD read_active_source.
    result-status = 'INVALID_INPUT'.
    CHECK start_line >= 1 AND max_lines >= 1 AND max_lines <= 200 AND name IS NOT INITIAL
      AND strlen( name ) <= 40 AND name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'.
    IF kind <> 'FUNC' AND kind <> 'CLAS' AND kind <> 'INTF' AND kind <> 'PROG' AND kind <> 'INCL'. RETURN. ENDIF.
    " 低层接口也从目录解析真实所有者。调用方传入的包或宿主不能代替对象授权。
    DATA(identity) = NEW zcl_ai_repository( )->get_object_info( VALUE #(
      object_name = name object_type = kind package_name = package_name ) ).
    IF identity-status <> 'OK' OR lines( identity-objects ) <> 1.
      result-status = 'SOURCE_UNAVAILABLE'.
      RETURN.
    ENDIF.
    IF identity-objects[ 1 ]-source_status <> 'READABLE'.
      result-status = 'SOURCE_UNAVAILABLE'. RETURN.
    ENDIF.
    DATA(segment) = cl_http_utility=>escape_url( to_lower( name ) ).
    DATA target TYPE string.
    IF kind = 'FUNC'.
      CHECK strlen( name ) <= 30 AND owner_name IS NOT INITIAL AND strlen( owner_name ) <= 30
        AND owner_name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
        AND package_name IS NOT INITIAL AND strlen( package_name ) <= 30
        AND package_name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'.
      DATA(group_segment) = cl_http_utility=>escape_url( to_lower( owner_name ) ).
      target = |/sap/bc/adt/functions/groups/{ group_segment }/fmodules/{ segment }|.
      DATA(metadata) = request( |{ target }?version=active| ).
      result-status = metadata-status.
      CHECK result-status = 'OK'.

      " SP03 按全局函数名定位，URL 的组即使写错也可能成功。核对实际容器后才取源码。
      result-status = 'ADT_INVALID_RESPONSE'.
      DATA(root) = xml_root( body = metadata-body uri = gc_function_module name = 'abapFunctionModule' ).
      CHECK root IS BOUND AND root->get_attribute_ns( name = 'name' uri = gc_core ) = name
        AND root->get_attribute_ns( name = 'type' uri = gc_core ) = 'FUGR/FF'
        AND root->get_attribute_ns( name = 'version' uri = gc_core ) = 'active'
        AND root->get_attribute_ns( name = 'sourceUri' uri = gc_abap_source ) = 'source/main'.
      DATA(containers) = root->get_elements_by_tag_name_ns( name = 'containerRef' uri = gc_core depth = 1 ).
      CHECK containers->get_length( ) = 1.
      DATA container TYPE REF TO if_ixml_element.
      container ?= containers->get_item( 0 ).
      CHECK container IS BOUND AND container->get_attribute_ns( name = 'type' uri = gc_core ) = 'FUGR/F'
        AND container->get_attribute_ns( name = 'name' uri = gc_core ) = owner_name
        AND container->get_attribute_ns( name = 'packageName' uri = gc_core ) = package_name.
    ELSE.
      DATA(path) = COND string( WHEN kind = 'CLAS' THEN 'oo/classes' WHEN kind = 'INTF' THEN 'oo/interfaces'
        WHEN kind = 'PROG' THEN 'programs/programs' WHEN kind = 'INCL' THEN 'programs/includes' ).
      CHECK path IS NOT INITIAL.
      target = |/sap/bc/adt/{ path }/{ segment }|.
    ENDIF.
    DATA(reply) = request( uri = |{ target }/source/main?version=active| accept = 'text/plain' ).
    result-status = reply-status.
    CHECK result-status = 'OK'.
    IF xstrlen( reply-body ) > 2097152. result-status = 'SOURCE_LIMIT'. RETURN. ENDIF.
    DATA(text) = cl_abap_codepage=>convert_from( reply-body ).
    DATA(newline) = cl_abap_char_utilities=>newline.
    REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>cr_lf IN text WITH newline.
    DATA(rows) = VALUE string_table( ).
    IF text IS NOT INITIAL.
      SPLIT text AT newline INTO TABLE rows.
      DATA(last_char) = strlen( text ) - 1.
      IF text+last_char(1) = newline. DELETE rows INDEX lines( rows ). ENDIF.
    ENDIF.
    result-total_lines = lines( rows ).
    IF start_line > result-total_lines.
      result-status = 'END_OF_SOURCE'. RETURN.
    ENDIF.
    result-start_line = start_line.
    result-end_line = start_line + nmin( val1 = max_lines val2 = result-total_lines - start_line + 1 ) - 1.
    IF result-end_line < result-total_lines. result-next_start_line = result-end_line + 1. ENDIF.
    DATA(page) = VALUE string_table( ).
    LOOP AT rows INTO DATA(row) FROM result-start_line TO result-end_line.
      APPEND row TO page.
    ENDLOOP.
    CONCATENATE LINES OF page INTO result-source SEPARATED BY newline.
  ENDMETHOD.

  METHOD read_message_text.
    CONSTANTS lc_max_bytes TYPE i VALUE 524288.
    result-status = 'INVALID_INPUT'.
    CHECK name IS NOT INITIAL AND strlen( name ) <= 20 AND name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
      AND package_name IS NOT INITIAL AND strlen( package_name ) <= 30
      AND package_name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
      AND strlen( message_number ) = 3 AND message_number CO '0123456789'.
    DATA(segment) = cl_http_utility=>escape_url( to_lower( name ) ).
    DATA(reply) = request( |/sap/bc/adt/messageclass/{ segment }?version=active| ).
    result-status = reply-status.
    CHECK result-status = 'OK'.
    IF xstrlen( reply-body ) > lc_max_bytes. result-status = 'ADT_RESPONSE_LIMIT'. RETURN. ENDIF.

    " SP03 的单条接口可能回空，按精确编号从经过身份核对的活动消息类提取短文本。
    result-status = 'ADT_INVALID_RESPONSE'.
    DATA(root) = xml_root( body = reply-body uri = gc_message_class name = 'messageClass' max_bytes = lc_max_bytes ).
    CHECK root IS BOUND AND root->get_attribute_ns( name = 'name' uri = gc_core ) = name
      AND root->get_attribute_ns( name = 'type' uri = gc_core ) = 'MSAG/N'
      AND root->get_attribute_ns( name = 'version' uri = gc_core ) = 'active'.
    DATA(packages) = root->get_elements_by_tag_name_ns( name = 'packageRef' uri = gc_core depth = 1 ).
    CHECK packages->get_length( ) = 1.
    DATA package TYPE REF TO if_ixml_element.
    package ?= packages->get_item( 0 ).
    CHECK package IS BOUND AND package->get_attribute_ns( name = 'name' uri = gc_core ) = package_name
      AND package->get_attribute_ns( name = 'type' uri = gc_core ) = 'DEVC/K'.

    DATA(messages) = root->get_elements_by_tag_name_ns( name = 'messages' uri = gc_message_class depth = 1 ).
    DATA(count) = messages->get_length( ).
    DATA(matched) = abap_false.
    DATA message_node TYPE REF TO if_ixml_element.
    DATA short_text TYPE string.
    DO count TIMES.
      message_node ?= messages->get_item( sy-index - 1 ).
      CHECK message_node IS BOUND AND message_node->get_attribute_ns( name = 'msgno' uri = gc_message_class ) = message_number.
      IF matched = abap_true. RETURN. ENDIF.
      matched = abap_true.
      short_text = message_node->get_attribute_ns( name = 'msgtext' uri = gc_message_class ).
    ENDDO.
    result-status = 'NOT_FOUND'.
    CHECK matched = abap_true AND short_text IS NOT INITIAL.
    result-status = 'OK'.
    result-short_text = short_text.
  ENDMETHOD.
ENDCLASS.
