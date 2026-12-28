CLASS zcl_ai_tool_query_adt DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    TYPES: BEGIN OF ty_input,
             operation TYPE string,
             object_type TYPE string,
             object_name TYPE string,
             package_name TYPE string,
             start_line TYPE i,
             max_results TYPE i,
             node_kind TYPE string,
             after_name TYPE string,
             message_number TYPE string,
             owner_program TYPE string,
             language TYPE string,
             text_category TYPE string,
             text_key TYPE string,
             message_detail TYPE string,
             message_v1 TYPE string,
             message_v2 TYPE string,
             message_v3 TYPE string,
             message_v4 TYPE string,
             screen_number TYPE string,
             gui_status TYPE string,
           END OF ty_input,
           BEGIN OF ty_main_program,
             name TYPE string,
             package_name TYPE string,
           END OF ty_main_program,
           BEGIN OF ty_operation,
             operation TYPE string,
             object_types TYPE string,
             query_purpose TYPE string,
             evidence_source TYPE string,
           END OF ty_operation,
           ty_operations TYPE STANDARD TABLE OF ty_operation WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string,
             message TYPE string,
             operation TYPE string,
             object_type TYPE string,
             object_name TYPE string,
             package_name TYPE string,
             evidence_basis TYPE string,
             limited TYPE abap_bool,
             operations TYPE ty_operations,
             objects TYPE zcl_ai_repository=>ty_object_infos,
             source_page TYPE zcl_ai_adt_reader=>ty_source_page,
             syntax TYPE zcl_ai_syntax_check=>ty_result,
             atc TYPE zcl_ai_adt_reader=>ty_atc_result,
             components TYPE zcl_ai_adt_reader=>ty_components,
             structure TYPE zcl_ai_repo_structure=>ty_result,
             next_request TYPE ty_input,
             main_programs TYPE STANDARD TABLE OF ty_main_program WITH EMPTY KEY,
             message_number TYPE string,
             short_text TYPE string,
             repository_text TYPE zcl_ai_repo_text_reader=>ty_text_result,
             dynpro TYPE zcl_ai_dynpro_reader=>ty_result,
           END OF ty_result.
    CLASS-METHODS operations RETURNING VALUE(result) TYPE ty_operations.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
    METHODS query IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    METHODS read_main_programs IMPORTING name TYPE progname package_name TYPE string io_repo TYPE REF TO zcl_ai_repository limit TYPE i
      CHANGING result TYPE ty_result.
    METHODS read_message_text IMPORTING message_number TYPE string CHANGING result TYPE ty_result.
ENDCLASS.

CLASS zcl_ai_tool_query_adt IMPLEMENTATION.
  METHOD operations.
    result = VALUE #(
      ( operation = 'CAPABILITIES' query_purpose = 'List available QUERY_ADT operations' evidence_source = 'ZAI_QUERY_CATALOG' )
      ( operation = 'OBJECT_INFO' object_types = 'PROG INCL CLAS INTF FUGR FUNC METH TRAN DEVC TABL DTEL DOMA or empty'
        query_purpose = 'Resolve an exact repository identity and package; transactions include the entry' evidence_source = 'SAP_REPOSITORY_AND_ADT' )
      ( operation = 'OBJECT_SEARCH' object_types = 'PROG INCL CLAS INTF DEVC TABL DTEL DOMA or empty'
        query_purpose = 'Find objects by exact name or a prefix followed by *' evidence_source = 'ADT_OBJECT_SEARCH' )
      ( operation = 'PACKAGE_CONTENTS' object_types = 'Exact R3TR type or empty'
        query_purpose = 'List direct visible directory entries in one package' evidence_source = 'ADT_PACKAGE_AND_TADIR' )
      ( operation = 'ACTIVE_SOURCE' object_types = 'PROG INCL CLAS INTF FUNC'
        query_purpose = 'Read a page of the active ADT source document' evidence_source = 'ADT_ACTIVE_SOURCE_DOCUMENT' )
      ( operation = 'OBJECT_STRUCTURE' object_types = 'CLAS INTF FUGR PROG'
        query_purpose = 'List class/interface declarations or one page of verified function-group/program members' evidence_source = 'ACTIVE_REPOSITORY_STRUCTURE' )
      ( operation = 'INCLUDE_CONTEXT' object_types = 'INCL'
        query_purpose = 'Find visible main programs using a physical Include' evidence_source = 'ADT_INCLUDE_METADATA_AND_D010INC' )
      ( operation = 'PROGRAM_TEXT' object_types = 'PROG INCL'
        query_purpose = 'Read an active program text pool by host, language, category and optional key' evidence_source = 'SAP_ACTIVE_TEXTPOOL' )
      ( operation = 'MESSAGE_TEXT' object_types = 'MSAG'
        query_purpose = 'Read SE91 short text or long documentation by message class and three-digit number' evidence_source = 'ADT_ACTIVE_MESSAGE_CLASS_OR_T100_DOCU' )
      ( operation = 'SCREEN_DETAILS' object_types = 'PROG'
        query_purpose = 'Page active screen elements, flow logic, static module declarations and subscreen operands. Static evidence only' evidence_source = 'ACTIVE_DYNPRO' )
      ( operation = 'GUI_STATUS' object_types = 'PROG'
        query_purpose = 'Read the active function codes and assigned keys for one exact GUI status' evidence_source = 'ACTIVE_GUI_STATUS' )
      ( operation = 'ATC_STATIC' object_types = 'Z/Y CLAS or executable PROG'
        query_purpose = 'Run the fixed static complexity checks on one active custom object when ATC is explicitly requested' evidence_source = 'SAP_ATC_STATIC_COMPLEXITY' )
      ( operation = 'CHECK_SYNTAX' object_types = 'PROG INCL CLAS METH'
        query_purpose = 'Check the syntax of the saved active object' evidence_source = 'ADT_ACTIVE_SYNTAX_CHECK' ) ).
  ENDMETHOD.

  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'QUERY_ADT'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Read-only SAP repository queries. Use it for ADT requests, package contents, class/interface/function-group/program structure, and Include contexts.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'operation'.
    LOOP AT operations( ) INTO DATA(item).
      IF desc-description IS NOT INITIAL. desc-description = desc-description && `; `. ENDIF.
      desc-description = desc-description && item-operation && `: ` && item-query_purpose.
    ENDLOOP.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_type'.
    desc-description = `CLAS/INTF/FUGR/PROG for OBJECT_STRUCTURE, INCL for INCLUDE_CONTEXT, PROG/INCL for PROGRAM_TEXT, and PROG/INCL/CLAS/INTF/FUNC for ACTIVE_SOURCE. ` &&
      `Use MSAG for MESSAGE_TEXT and PROG for SCREEN_DETAILS or GUI_STATUS. For PACKAGE_CONTENTS accept an optional repository type such as CLAS. ` &&
      `Leave empty for CAPABILITIES or automatic object identity/search.`.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'node_kind'.
    desc-description = 'Only for FUGR/PROG OBJECT_STRUCTURE. FUNCTION (FUGR only), INCLUDE or SCREEN. Defaults to FUNCTION for FUGR and INCLUDE for PROG.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'after_name'.
    desc-description = 'Only for FUGR/PROG OBJECT_STRUCTURE. Copy next_request.after_name from the last page, or leave empty for the first page.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_name'. desc-description = 'Exact object or package name. OBJECT_SEARCH also accepts at least three leading characters followed by one *. Leave empty for CAPABILITIES.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'package_name'. desc-description = 'Exact package restriction. For PACKAGE_CONTENTS leave empty or repeat the target package. For other operations use empty string when unrestricted.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'start_line'. desc-description = 'First ADT line for ACTIVE_SOURCE. SCREEN_DETAILS pages flow lines and elements in parallel; GUI_STATUS pages functions. Start at 0 or 1 and follow next_request.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'max_results'.
    desc-description = `0 selects the defaults. Up to 200 lines for ACTIVE_SOURCE or PROGRAM_TEXT, 40 entries for PACKAGE_CONTENTS, OBJECT_STRUCTURE and INCLUDE_CONTEXT. ` &&
      `For ATC_STATIC use 1 to 25 findings (default 10). For SCREEN_DETAILS and GUI_STATUS use 1..40 per list. For PACKAGE_CONTENTS use the requested count and stop once it is met.`.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'message_number'. desc-description = 'Only for MESSAGE_TEXT. Use exactly three digits, e.g. 001. Leave empty for other operations.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'owner_program'. desc-description = 'Optional exact host of an Include for PROGRAM_TEXT. Required when more than one host is visible.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'language'. desc-description = 'Optional SAP or two-letter ISO language for PROGRAM_TEXT, MESSAGE_TEXT or GUI_STATUS. No translation fallback.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'text_category'. desc-description = 'For PROGRAM_TEXT use SYMBOL, SELECTION, TITLE, LIST_HEADING, COLUMN_HEADING, a stored textpool ID, or empty for all.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'text_key'. desc-description = 'Exact key for PROGRAM_TEXT, e.g. TEXT-001 or a selection parameter name. Leave empty for a category listing.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'message_detail'. desc-description = 'For MESSAGE_TEXT use LONG for SE91 documentation, SHORT for exact-language short text, or empty for the original ADT short text.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'message_v1'. desc-description = 'Optional actual first message value. Leave empty when the runtime value is unknown.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'message_v2'. desc-description = 'Optional actual second message value. Leave empty when unknown.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'message_v3'. desc-description = 'Optional actual third message value. Leave empty when unknown.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'message_v4'. desc-description = 'Optional actual fourth message value. Leave empty when unknown.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'screen_number'. desc-description = 'Only for SCREEN_DETAILS. Four-digit classic screen number, including leading zeroes, such as 0100.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'gui_status'. desc-description = 'Only for GUI_STATUS. Exact active PF-STATUS name in the selected host program.'.
    APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO ty_result.
    DATA input TYPE ty_input.
    FIELD-SYMBOLS <input> TYPE any.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED AND cl_abap_typedescr=>describe_by_data( <input> )->kind = cl_abap_typedescr=>kind_struct.
      MOVE-CORRESPONDING <input> TO input.
      output->* = query( input ).
    ELSE.
      output->status = 'INVALID_INPUT'.
      output->message = 'Provide an ADT operation and an exact object name.'.
    ENDIF.
    result-name = 'QUERY_ADT'. result-tool_call_id = tool_call_id. result-data = output.
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.

  METHOD query.
    DATA(operation) = to_upper( condense( input-operation ) ).
    DATA(kind) = to_upper( condense( input-object_type ) ).
    DATA(name) = to_upper( condense( input-object_name ) ).
    DATA(package_name) = to_upper( condense( input-package_name ) ).
    DATA(catalog) = operations( ).
    result-status = 'INVALID_INPUT'.
    IF NOT line_exists( catalog[ operation = operation ] ).
      result-message = 'Use CAPABILITIES to obtain the available QUERY_ADT operations.'. RETURN.
    ENDIF.
    result-operation = operation.
    IF operation = 'CAPABILITIES'.
      result-status = 'OK'. result-evidence_basis = 'ZAI_QUERY_CATALOG'. result-operations = catalog. RETURN.
    ENDIF.
    IF name IS INITIAL OR strlen( package_name ) > 30 OR package_name CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
       OR input-start_line < 0 OR input-max_results < 0.
      result-message = 'Provide an object name, an optional exact package, and nonnegative limits.'. RETURN.
    ENDIF.
    result-object_type = kind. result-object_name = name. result-package_name = package_name.
    IF operation = 'SCREEN_DETAILS' OR operation = 'GUI_STATUS'.
      IF kind <> 'PROG' OR ( operation = 'SCREEN_DETAILS' AND input-gui_status IS NOT INITIAL )
        OR ( operation = 'GUI_STATUS' AND input-screen_number IS NOT INITIAL ).
        result-message = 'Use an exact PROG host and the matching screen or GUI status key.'. RETURN.
      ENDIF.
      IF operation = 'SCREEN_DETAILS'.
        result-dynpro = zcl_ai_dynpro_reader=>read_screen( program_name = name package_name = package_name
          screen_number = input-screen_number max_results = input-max_results start_line = input-start_line ).
      ELSE.
        result-dynpro = zcl_ai_dynpro_reader=>read_status( program_name = name package_name = package_name
          gui_status = input-gui_status language = input-language max_results = input-max_results start_line = input-start_line ).
      ENDIF.
      result-status = result-dynpro-status.
      result-message = result-dynpro-message.
      result-package_name = result-dynpro-package_name.
      result-evidence_basis = result-dynpro-evidence_basis.
      result-limited = result-dynpro-limited.
      IF result-status = 'OK' AND result-dynpro-next_start_line > 0.
        result-next_request = VALUE #( operation = operation object_type = 'PROG' object_name = result-dynpro-program_name
          package_name = result-dynpro-package_name start_line = result-dynpro-next_start_line max_results = input-max_results
          screen_number = result-dynpro-screen_number gui_status = result-dynpro-gui_status ).
        IF operation = 'GUI_STATUS'. result-next_request-language = result-dynpro-language. ENDIF.
      ENDIF.
      RETURN.
    ENDIF.
    IF operation = 'PROGRAM_TEXT'.
      result-repository_text = zcl_ai_repo_text_reader=>read_program_text( program_name = name object_type = kind
        package_name = package_name owner_program = input-owner_program language = input-language
        text_id = input-text_category text_key = input-text_key max_results = input-max_results ).
      result-status = result-repository_text-status.
      result-message = result-repository_text-message.
      result-package_name = result-repository_text-package_name.
      result-evidence_basis = result-repository_text-evidence_basis.
      result-limited = result-repository_text-limited.
      RETURN.
    ENDIF.
    IF operation = 'MESSAGE_TEXT'.
      DATA(detail) = to_upper( condense( input-message_detail ) ).
      IF kind <> 'MSAG' OR ( detail IS NOT INITIAL AND detail <> 'SHORT' AND detail <> 'LONG' ).
        result-message = 'Use MSAG and SHORT or LONG for a detailed message lookup.'. RETURN.
      ENDIF.
      IF detail IS INITIAL AND input-language IS INITIAL AND input-message_v1 IS INITIAL AND input-message_v2 IS INITIAL
         AND input-message_v3 IS INITIAL AND input-message_v4 IS INITIAL.
        read_message_text( EXPORTING message_number = input-message_number CHANGING result = result ).
        RETURN.
      ENDIF.
      result-repository_text = zcl_ai_repo_text_reader=>read_message_long_text( message_class = name
        message_number = input-message_number package_name = package_name language = input-language
        message_v1 = input-message_v1 message_v2 = input-message_v2 message_v3 = input-message_v3 message_v4 = input-message_v4
        include_long_text = CONV abap_bool( boolc( detail = 'LONG' ) ) ).
      result-message_number = input-message_number.
      result-status = result-repository_text-status.
      result-message = result-repository_text-message.
      result-package_name = result-repository_text-package_name.
      result-evidence_basis = result-repository_text-evidence_basis.
      result-short_text = result-repository_text-short_text.
      result-limited = result-repository_text-limited.
      RETURN.
    ENDIF.
    DATA(lookup) = VALUE zcl_ai_repository=>ty_info_input( object_name = name object_type = kind package_name = package_name ).
    DATA requested_objects TYPE zcl_ai_repository=>ty_info_result.
    DATA(limit) = COND i( WHEN input-max_results > 0 THEN input-max_results ELSE 20 ).

    DATA(repo) = NEW zcl_ai_repository( ).
    CASE operation.
      WHEN 'OBJECT_INFO'.
        IF name CS '*'. result-message = 'Use OBJECT_SEARCH for a name prefix.'. RETURN. ENDIF.
        requested_objects = repo->get_object_info( input = lookup iv_include_transactions = abap_true iv_adt_lookup = abap_true ).
        result-evidence_basis = 'SAP_REPOSITORY_AND_ADT'.
      WHEN 'OBJECT_SEARCH'.
        requested_objects = repo->search_adt_catalog( lookup ).
        result-evidence_basis = 'ADT_OBJECT_SEARCH'.
      WHEN 'PACKAGE_CONTENTS'.
        requested_objects = repo->list_package_objects( input = lookup iv_limit = limit ).
        result-evidence_basis = 'ADT_PACKAGE_AND_TADIR'.
      WHEN 'CHECK_SYNTAX'.
        result-syntax = NEW zcl_ai_syntax_check( )->check_syntax( VALUE #(
          object_type = kind object_name = name package_name = package_name max_messages = input-max_results ) ).
        result-status = result-syntax-status. result-message = result-syntax-message.
        result-evidence_basis = 'ADT_ACTIVE_SYNTAX_CHECK'. RETURN.
      WHEN 'ATC_STATIC'.
        result-atc = NEW zcl_ai_syntax_check( )->check_static_atc( VALUE #(
          object_type = kind object_name = name package_name = package_name max_messages = input-max_results ) ).
        result-status = result-atc-status. result-message = result-atc-message. result-limited = result-atc-truncated.
        IF result-atc-source_version = 'ACTIVE'.
          result-evidence_basis = 'SAP_ATC_STATIC_COMPLEXITY'.
          result-package_name = result-atc-package_name.
        ENDIF.
        RETURN.
    ENDCASE.
    IF result-evidence_basis IS NOT INITIAL.
      result-status = requested_objects-status. result-message = requested_objects-message.
      result-objects = requested_objects-objects. result-limited = requested_objects-search_limited. RETURN.
    ENDIF.

    IF strlen( name ) > 40 OR name CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
       OR ( operation = 'OBJECT_STRUCTURE' AND kind <> 'CLAS' AND kind <> 'INTF' AND kind <> 'FUGR' AND kind <> 'PROG' )
       OR ( operation = 'INCLUDE_CONTEXT' AND kind <> 'INCL' )
       OR ( operation = 'ACTIVE_SOURCE' AND kind <> 'CLAS' AND kind <> 'INTF' AND kind <> 'PROG' AND kind <> 'INCL' AND kind <> 'FUNC' )
       OR ( operation = 'ACTIVE_SOURCE' AND limit > 200 ) OR ( operation <> 'ACTIVE_SOURCE' AND limit > 40 ).
      result-message = 'Use the object type and limits supported by this operation. See CAPABILITIES.'. RETURN.
    ENDIF.
    DATA(identity) = repo->get_object_info( VALUE #( object_name = name object_type = kind package_name = package_name ) ).
    IF identity-status <> 'OK' OR lines( identity-objects ) <> 1 OR identity-objects[ 1 ]-source_status <> 'READABLE'
      OR ( kind = 'FUNC' AND identity-objects[ 1 ]-owner_type <> 'FUGR' ).
      result-status = 'NOT_FOUND'. result-message = 'No visible active object in the requested scope.'. RETURN.
    ENDIF.
    result-package_name = identity-objects[ 1 ]-package_name.
    TRY.
        CASE operation.
          WHEN 'OBJECT_STRUCTURE'.
            IF kind = 'FUGR' OR kind = 'PROG'.
              result-structure = zcl_ai_repo_structure=>read( root = identity-objects[ 1 ] package_name = package_name
                node_kind = to_upper( condense( input-node_kind ) ) after_name = to_upper( condense( input-after_name ) ) page_size = limit ).
              result-status = result-structure-status.
              result-message = result-structure-message.
              result-limited = result-structure-limited.
              result-evidence_basis = 'ACTIVE_REPOSITORY_STRUCTURE'.
              IF result-structure-next_after_name IS NOT INITIAL.
                result-next_request = VALUE #( operation = operation object_type = kind object_name = name package_name = package_name
                  node_kind = result-structure-node_kind after_name = result-structure-next_after_name max_results = limit ).
              ENDIF.
              RETURN.
            ENDIF.
            DATA(structure) = zcl_ai_adt_reader=>read_structure( name = name kind = kind ).
            result-status = structure-status.
            IF structure-status = 'OK'.
              result-components = structure-components.
              result-limited = structure-limited.
              IF input-max_results > 0 AND lines( result-components ) > limit.
                DATA(next_component) = limit + 1.
                DELETE result-components FROM next_component.
                result-limited = abap_true.
              ENDIF.
              result-evidence_basis = 'ADT_ACTIVE_OBJECT_STRUCTURE'.
            ENDIF.
          WHEN 'INCLUDE_CONTEXT'.
            read_main_programs( EXPORTING name = CONV #( name ) package_name = package_name io_repo = repo limit = limit CHANGING result = result ).
          WHEN 'ACTIVE_SOURCE'.
            DATA(start_line) = nmax( val1 = 1 val2 = input-start_line ).
            IF input-max_results = 0. limit = 120. ENDIF.
            result-source_page = zcl_ai_adt_reader=>read_active_source( name = name kind = kind start_line = start_line max_lines = limit
              owner_name = identity-objects[ 1 ]-owner_name package_name = result-package_name ).
            result-status = result-source_page-status.
            IF result-status = 'OK' OR result-status = 'END_OF_SOURCE'.
              result-evidence_basis = 'ADT_ACTIVE_SOURCE_DOCUMENT'.
              result-limited = boolc( result-source_page-next_start_line > 0 ).
            ENDIF.
        ENDCASE.
      CATCH cx_root.
        CLEAR: result-components, result-structure, result-next_request, result-main_programs, result-source_page, result-evidence_basis.
        result-status = 'ADT_UNAVAILABLE'.
    ENDTRY.
    IF result-message IS INITIAL.
      CASE result-status.
        WHEN 'NO_AUTHORITY'. result-message = 'Access to this ADT resource was denied.'.
        WHEN 'ADT_UNSUPPORTED'. result-message = 'This ADT resource is unavailable on this SAP release or system.'.
        WHEN 'ADT_UNAVAILABLE'. result-message = 'The ADT request did not complete.'.
        WHEN 'ADT_INVALID_RESPONSE'. result-message = 'The ADT response did not verify the requested active object.'.
        WHEN 'SOURCE_LIMIT'. result-message = 'The active ADT document exceeds the maximum response size.'.
      ENDCASE.
    ENDIF.
  ENDMETHOD.

  METHOD read_main_programs.
    DATA(context) = zcl_ai_adt_reader=>read_include_context( CONV #( name ) ).
    result-status = context-status.
    CHECK context-status = 'OK'.

    CONSTANTS lc_scan_max TYPE i VALUE 100.
    DATA programs TYPE STANDARD TABLE OF progname WITH EMPTY KEY.
    DATA(fetch) = lc_scan_max + 1.
    SELECT DISTINCT master FROM d010inc INTO TABLE programs UP TO fetch ROWS
      WHERE include = name ORDER BY master.
    result-evidence_basis = 'ADT_INCLUDE_METADATA_AND_D010INC'.
    result-limited = boolc( lines( programs ) > lc_scan_max OR lines( programs ) <> context-indexed_count ).
    LOOP AT programs INTO DATA(program) TO lc_scan_max.
      DATA(match) = io_repo->get_object_info( VALUE #( object_type = 'PROG' object_name = program package_name = package_name ) ).
      CHECK match-status = 'OK' AND lines( match-objects ) = 1 AND match-objects[ 1 ]-source_status = 'READABLE'.
      IF lines( result-main_programs ) = limit. result-limited = abap_true. EXIT. ENDIF.
      APPEND VALUE #( name = match-objects[ 1 ]-object_name package_name = match-objects[ 1 ]-package_name ) TO result-main_programs.
    ENDLOOP.
    IF result-limited = abap_true.
      result-message = 'The active Include context could only be partially verified.'.
    ENDIF.
    IF result-main_programs IS INITIAL.
      IF result-limited = abap_true.
        result-status = 'SEARCH_INCOMPLETE'.
      ELSE.
        result-status = 'NOT_FOUND'. result-message = 'No visible program in the requested scope is indexed for this Include.'.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD read_message_text.
    DATA(name) = result-object_name.
    IF result-object_type <> 'MSAG' OR strlen( name ) > 20 OR name CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
       OR strlen( message_number ) <> 3 OR message_number CN '0123456789'.
      result-message = 'Use an exact MSAG message class and a three-digit message number.'.
      RETURN.
    ENDIF.
    result-message_number = message_number.

    DATA actual_package TYPE devclass.
    DATA message_class_key TYPE tadir-obj_name.
    message_class_key = name.
    TRY.
        SELECT SINGLE devclass FROM tadir INTO actual_package
          WHERE pgmid = 'R3TR' AND object = 'MSAG' AND obj_name = message_class_key AND delflag = space.
        IF sy-subrc <> 0 OR actual_package IS INITIAL
           OR ( result-package_name IS NOT INITIAL AND result-package_name <> actual_package ).
          result-status = 'NOT_FOUND'. result-message = 'No message class in the requested package scope.'. RETURN.
        ENDIF.
        AUTHORITY-CHECK OBJECT 'S_DEVELOP' ID 'ACTVT' FIELD '03' ID 'DEVCLASS' FIELD actual_package
          ID 'OBJTYPE' FIELD 'MSAG' ID 'OBJNAME' FIELD message_class_key ID 'P_GROUP' FIELD space.
        IF sy-subrc <> 0.
          result-status = 'NO_AUTHORITY'. result-message = 'Display access to this message class was denied.'. RETURN.
        ENDIF.
        result-package_name = actual_package.
        DATA(message_text) = zcl_ai_adt_reader=>read_message_text(
          name = name package_name = result-package_name message_number = message_number ).
        result-status = message_text-status.
        CASE result-status.
          WHEN 'OK'.
            result-short_text = message_text-short_text.
            result-evidence_basis = 'ADT_ACTIVE_MESSAGE_CLASS'.
            result-message = 'Short text as returned by ADT. Text language was not verified.'.
          WHEN 'NOT_FOUND'. result-message = 'No short text was returned for this number in the active message class.'.
          WHEN 'ADT_RESPONSE_LIMIT'. result-limited = abap_true. result-message = 'The active ADT message class exceeds the response limit.'.
          WHEN 'NO_AUTHORITY'. result-message = 'ADT denied display access to the message class.'.
          WHEN 'ADT_UNSUPPORTED'. result-message = 'The ADT message class resource is unavailable on this system.'.
          WHEN 'ADT_INVALID_RESPONSE'. result-message = 'The ADT response could not verify the requested message class or number.'.
          WHEN OTHERS. result-message = 'The ADT message text request could not be completed.'.
        ENDCASE.
      CATCH cx_root.
        CLEAR: result-short_text, result-evidence_basis.
        result-status = 'ADT_UNAVAILABLE'. result-message = 'The ADT message text request could not be completed.'.
    ENDTRY.
  ENDMETHOD.
ENDCLASS.
