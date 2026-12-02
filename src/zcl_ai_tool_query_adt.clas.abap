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
             message_number TYPE string,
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
             components TYPE zcl_ai_adt_reader=>ty_components,
             main_programs TYPE STANDARD TABLE OF ty_main_program WITH EMPTY KEY,
             message_number TYPE string,
             short_text TYPE string,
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
      ( operation = 'OBJECT_INFO' object_types = 'PROG INCL CLAS INTF FUNC METH TRAN DEVC TABL DTEL DOMA or empty'
        query_purpose = 'Resolve an exact repository identity and package; transactions include the entry' evidence_source = 'SAP_REPOSITORY_AND_ADT' )
      ( operation = 'OBJECT_SEARCH' object_types = 'PROG INCL CLAS INTF DEVC TABL DTEL DOMA or empty'
        query_purpose = 'Find objects by exact name or a prefix followed by *' evidence_source = 'ADT_OBJECT_SEARCH' )
      ( operation = 'PACKAGE_CONTENTS' object_types = 'Exact R3TR type or empty'
        query_purpose = 'List direct visible directory entries in one package' evidence_source = 'ADT_PACKAGE_AND_TADIR' )
      ( operation = 'ACTIVE_SOURCE' object_types = 'PROG INCL CLAS INTF FUNC'
        query_purpose = 'Read a page of the active ADT source document' evidence_source = 'ADT_ACTIVE_SOURCE_DOCUMENT' )
      ( operation = 'OBJECT_STRUCTURE' object_types = 'CLAS INTF'
        query_purpose = 'List directly declared components in a class or interface' evidence_source = 'ADT_ACTIVE_OBJECT_STRUCTURE' )
      ( operation = 'INCLUDE_CONTEXT' object_types = 'INCL'
        query_purpose = 'Find visible main programs using a physical Include' evidence_source = 'ADT_INCLUDE_METADATA_AND_D010INC' )
      ( operation = 'MESSAGE_TEXT' object_types = 'MSAG'
        query_purpose = 'Read one short message text by exact message class and three-digit number' evidence_source = 'ADT_ACTIVE_MESSAGE_CLASS' )
      ( operation = 'CHECK_SYNTAX' object_types = 'PROG INCL CLAS METH'
        query_purpose = 'Check the syntax of the saved active object' evidence_source = 'ADT_ACTIVE_SYNTAX_CHECK' ) ).
  ENDMETHOD.

  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'QUERY_ADT'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Read-only ADT repository queries. Use it for ADT requests, package contents, class or interface structure, Include contexts, or to list its capabilities. Specialized ZAI tools remain the default for their tasks.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'operation'.
    LOOP AT operations( ) INTO DATA(item).
      IF desc-description IS NOT INITIAL. desc-description = desc-description && `; `. ENDIF.
      desc-description = desc-description && item-operation && `: ` && item-query_purpose.
    ENDLOOP.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_type'.
    desc-description = `Use CLAS or INTF for OBJECT_STRUCTURE, INCL for INCLUDE_CONTEXT, and PROG/INCL/CLAS/INTF/FUNC for ACTIVE_SOURCE. ` &&
      `Use MSAG for MESSAGE_TEXT. For PACKAGE_CONTENTS accept an optional repository type such as CLAS. ` &&
      `Leave empty for CAPABILITIES or automatic object identity/search.`.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_name'. desc-description = 'Exact object or package name. OBJECT_SEARCH also accepts at least three leading characters followed by one *. Leave empty for CAPABILITIES.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'package_name'. desc-description = 'Exact package restriction. For PACKAGE_CONTENTS leave empty or repeat the target package. For other operations use empty string when unrestricted.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'start_line'. desc-description = 'For ACTIVE_SOURCE, first ADT document line. Use 0 for the default (1) and for other operations.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'max_results'.
    desc-description = `0 selects the defaults. Up to 200 lines for ACTIVE_SOURCE, 40 entries for PACKAGE_CONTENTS, OBJECT_STRUCTURE and INCLUDE_CONTEXT. ` &&
      `For PACKAGE_CONTENTS use the exact count requested within the supported limit and stop once the requested entries are returned. Use 0 for other operations.`.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'message_number'. desc-description = 'Only for MESSAGE_TEXT. Use exactly three digits, e.g. 001. Leave empty for other operations.'.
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
    IF operation = 'MESSAGE_TEXT'.
      read_message_text( EXPORTING message_number = input-message_number CHANGING result = result ).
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
    ENDCASE.
    IF result-evidence_basis IS NOT INITIAL.
      result-status = requested_objects-status. result-message = requested_objects-message.
      result-objects = requested_objects-objects. result-limited = requested_objects-search_limited. RETURN.
    ENDIF.

    IF strlen( name ) > 40 OR name CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
       OR ( operation = 'OBJECT_STRUCTURE' AND kind <> 'CLAS' AND kind <> 'INTF' )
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
        CLEAR: result-components, result-main_programs, result-source_page, result-evidence_basis.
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
