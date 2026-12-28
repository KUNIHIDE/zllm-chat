CLASS zcl_ai_tool_call_hier DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_call_hier IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_call_hierarchy=>ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'GET_CALL_HIERARCHY'. result-type = zif_llm_tool=>type_function.
    result-description = 'Navigate verified static calls in either direction. Each contexts row is one call site with original arguments and enclosing clauses. '
      && 'For FORM PHYSICAL=>ROUTINE only, contexts list explicit statements in that FORM, without guards, bindings or target traversal. Use READ_SOURCE for surrounding logic. '
      && 'Compare sites separately. For FORM, parameters are positional only when matched. Guards are lexical, not proof of execution. '
      && 'Outgoing dynamic_sites are separate leads. Inspect operand, boundary, site and read_source_args. Only a literal method may have a candidate. No runtime target is asserted.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'object_type'.
    desc-description = 'METH, FUNC, LOCAL_METH, FORM, MODULE (outgoing only), or PROG (incoming SUBMIT only).'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_name'.
    desc-description = 'Exact function, OWNER=>METHOD, CLASS=>INTERFACE~METHOD, FORM name, MODULE name[:INPUT/:OUTPUT], or FORM PHYSICAL=>ROUTINE for local sites only. Empty for local lookup by line.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'main_program'.
    desc-description = 'Host for bare FORM, MODULE or LOCAL_METH. For PHYSICAL=>ROUTINE leave all host, physical source, package and line selectors empty. A shared Include alone cannot identify the host.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'physical_include'.
    desc-description = 'Physical source of definition for MODULE or LOCAL_METH, or when using source_line. Optional for bare FORM. Empty for FORM PHYSICAL=>ROUTINE.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'source_line'.
    desc-description = 'Physical line within the requested procedure, not its caller. Use 0 with an exact name.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'direction'. desc-description = 'INCOMING for callers, OUTGOING for callees. FORM PHYSICAL=>ROUTINE permits OUTGOING or empty only.'. APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'package_name'. desc-description = 'Exact package of the physical calling statement in either direction. Leave empty for FORM PHYSICAL=>ROUTINE.'. APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'depth'. desc-description = 'Levels in a single request: 1 by default, 2 maximum. FORM PHYSICAL=>ROUTINE permits 0 or 1 only.'. APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'max_results'. desc-description = 'Shared limit of verified call sites, 1 to 100, default 20.'. APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.
  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_call_hierarchy=>ty_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_call_hierarchy=>ty_input.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED.
      DATA(request) = <input>.
      " 反查时兼容单独的接口限定名。只认已核实接口，保留类实现原名及输入。
      IF to_upper( condense( request-object_type ) ) = 'METH' AND to_upper( condense( request-direction ) ) = 'INCOMING'
          AND request-object_name CS '~' AND request-object_name NS '=>' AND strlen( request-object_name ) <= 61.
        DATA(qualified) = to_upper( request-object_name ).
        SPLIT qualified AT '~' INTO TABLE DATA(parts).
        IF lines( parts ) = 2 AND parts[ 1 ] IS NOT INITIAL AND parts[ 2 ] IS NOT INITIAL
            AND strlen( parts[ 1 ] ) <= 30 AND strlen( parts[ 2 ] ) <= 30 AND qualified NA ' *+?%'.
          DATA(owner) = NEW zcl_ai_repository( )->get_object_info( VALUE #( object_type = 'INTF' object_name = parts[ 1 ] ) ).
          IF owner-status = 'OK' AND lines( owner-objects ) = 1 AND owner-objects[ 1 ]-object_type = 'INTF'
              AND owner-objects[ 1 ]-object_name = parts[ 1 ].
            request-object_name = parts[ 1 ] && '=>' && parts[ 2 ].
          ENDIF.
        ENDIF.
      ENDIF.
      output->* = NEW zcl_ai_call_hierarchy( )->get_call_hierarchy( request ).
    ELSE. output->status = 'INVALID_INPUT'. output->message = 'Missing hierarchy arguments.'. ENDIF.
    result-name = 'GET_CALL_HIERARCHY'. result-tool_call_id = tool_call_id. result-data = output. last_result = result.
  ENDMETHOD.
  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.
