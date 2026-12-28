CLASS zcl_ai_tool_search_source DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES zif_llm_tool.

    TYPES:
      BEGIN OF ty_input,
        query           TYPE string,
        search_mode     TYPE string,
        object_type     TYPE string,
        scope           TYPE string,
        package_name    TYPE string,
        main_program    TYPE string,
        physical_include TYPE string,
        max_results     TYPE i,
        context_before  TYPE i,
        context_after   TYPE i,
        case_sensitive  TYPE abap_bool,
        global_search   TYPE abap_bool,
      END OF ty_input.

    TYPES:
      BEGIN OF ty_output,
        status          TYPE string,
        query           TYPE string,
        search_mode     TYPE string,
        object_type     TYPE string,
        scope           TYPE string,
        scanned_objects TYPE i,
        match_count     TYPE i,
        truncated       TYPE sap_bool,
        matches         TYPE zcl_ai_repository=>ty_search_matches,
        message         TYPE string,
        package_name    TYPE string,
        read_objects    TYPE i,
        failed_objects  TYPE i,
        unavailable_objects TYPE i,
        stop_reason     TYPE string,
        main_program    TYPE string,
        physical_include TYPE string,
      END OF ty_output.

  PRIVATE SECTION.

    DATA:
      output TYPE ty_output.

    DATA mv_last_tool_call_id TYPE string.

ENDCLASS.



CLASS ZCL_AI_TOOL_SEARCH_SOURCE IMPLEMENTATION.


  METHOD zif_llm_tool~execute.

    DATA:
      ls_input  TYPE ty_input,
      ls_result TYPE zcl_ai_repository=>ty_search_result,
      lo_repo   TYPE REF TO zcl_ai_repository.

    FIELD-SYMBOLS:
      <input> TYPE any.


    CLEAR output.
    mv_last_tool_call_id = tool_call_id.

    IF data IS INITIAL.

      output-status =
        'ERROR'.
      output-stop_reason = 'ERROR'.

      output-message =
        'Tool input data is missing.'.

      GET REFERENCE OF output
        INTO result-data.

      result-name =
        'SEARCH_SOURCE'.

      result-tool_call_id =
        tool_call_id.

      RETURN.

    ENDIF.


    ASSIGN data->* TO <input>.


    IF sy-subrc <> 0.

      output-status =
        'ERROR'.
      output-stop_reason = 'ERROR'.

      output-message =
        'Unable to assign tool input data.'.

      GET REFERENCE OF output
        INTO result-data.

      result-name =
        'SEARCH_SOURCE'.

      result-tool_call_id =
        tool_call_id.

      RETURN.

    ENDIF.


    ls_input =
      <input>.


    CREATE OBJECT lo_repo.


    ls_result =
      lo_repo->search_code(
        iv_global_search  = ls_input-global_search
        iv_query          = ls_input-query
        iv_search_mode    = ls_input-search_mode
        iv_object_type    = ls_input-object_type
        iv_scope          = ls_input-scope
        iv_package        = ls_input-package_name
        iv_main_program   = ls_input-main_program
        iv_physical_include = ls_input-physical_include
        iv_max_results    = ls_input-max_results
        iv_context_before = ls_input-context_before
        iv_context_after  = ls_input-context_after
        iv_case_sensitive = ls_input-case_sensitive ).


    " 统一传递仓储层的命中、范围和读取统计；工具层负责外部状态和调用编号。
    MOVE-CORRESPONDING ls_result TO output.

    IF ls_result-success = abap_true.

      output-status =
        'OK'.

    ELSE.

      output-status =
        'ERROR'.

    ENDIF.


    GET REFERENCE OF output
      INTO result-data.


    result-name =
      'SEARCH_SOURCE'.

    result-tool_call_id =
      tool_call_id.

  ENDMETHOD.


  METHOD zif_llm_tool~get_result.

    CLEAR result.
    result-tool_call_id = mv_last_tool_call_id.

    GET REFERENCE OF output
      INTO result-data.

    result-name =
      'SEARCH_SOURCE'.

  ENDMETHOD.


  METHOD zif_llm_tool~get_tool_details.

    DATA:
      ls_input       TYPE ty_input,
      ls_parameters  TYPE zif_llm_tool=>tool_parameters,
      ls_description TYPE zif_llm_tool_parser=>def_description.


    CLEAR result.
    CLEAR ls_parameters.


    ls_parameters-data_desc ?=
      cl_abap_typedescr=>describe_by_data( ls_input ).


    CLEAR ls_description.

    ls_description-fieldname =
      'query'.

    ls_description-description =
      'Text or regular expression to search in ABAP source code.'.

    APPEND ls_description
      TO ls_parameters-descriptions.


    CLEAR ls_description.

    ls_description-fieldname =
      'search_mode'.

    ls_description-description =
      'Search mode: TEXT or REGEX. Default TEXT.'.

    APPEND ls_description
      TO ls_parameters-descriptions.


    CLEAR ls_description.

    ls_description-fieldname =
      'object_type'.

    ls_description-description =
      'Object filter. Use PROG, INCL or ALL. Native backend currently searches repository source units.'.

    APPEND ls_description
      TO ls_parameters-descriptions.


    CLEAR ls_description.

    ls_description-fieldname =
      'scope'.

    ls_description-description =
      'CUSTOMER, Z, Y or ALL. Empty defaults to ALL with a source anchor and CUSTOMER otherwise.'.

    APPEND ls_description
      TO ls_parameters-descriptions.


    CLEAR ls_description.

    ls_description-fieldname =
      'package_name'.

    ls_description-description =
      'Optional development package. Example: ZFI_CORE.'.

    APPEND ls_description
      TO ls_parameters-descriptions.

    APPEND VALUE #( fieldname = 'global_search' description =
      'False normally. True only for an intentional repository-wide search without a program, Include or package. Does not override user limits.' )
      TO ls_parameters-descriptions.
    APPEND VALUE #( fieldname = 'main_program' description =
      'Exact known main program. Searches it and its physical Includes. Empty means no main-program anchor.' )
      TO ls_parameters-descriptions.
    APPEND VALUE #( fieldname = 'physical_include' description =
      'Exact physical Include. If paired with main_program, must belong to it. Use empty when unknown.' )
      TO ls_parameters-descriptions.

    CLEAR ls_description.

    ls_description-fieldname =
      'max_results'.

    ls_description-description =
      'Maximum matching source lines returned. Default 20, maximum 100.'.

    APPEND ls_description
      TO ls_parameters-descriptions.


    CLEAR ls_description.

    ls_description-fieldname =
      'context_before'.

    ls_description-description =
      'Number of source lines before each match to return.'.

    APPEND ls_description
      TO ls_parameters-descriptions.


    CLEAR ls_description.

    ls_description-fieldname =
      'context_after'.

    ls_description-description =
      'Number of source lines after each match to return.'.

    APPEND ls_description
      TO ls_parameters-descriptions.


    CLEAR ls_description.

    ls_description-fieldname =
      'case_sensitive'.

    ls_description-description =
      'Whether the search is case-sensitive.'.

    APPEND ls_description
      TO ls_parameters-descriptions.


    result-name =
      'SEARCH_SOURCE'.

    result-description =
      'Searches SAP ABAP source code and returns object, include, line number, '
      && 'matching source line and surrounding source context. '
      && 'When the main program or Include is known, search within that anchor first. Each hit includes read_source_args.'.

    result-type =
      zif_llm_tool=>type_function.

    result-parameters =
      ls_parameters.

  ENDMETHOD.
ENDCLASS.
