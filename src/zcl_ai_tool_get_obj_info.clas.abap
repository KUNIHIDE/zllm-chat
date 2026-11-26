CLASS zcl_ai_tool_get_obj_info DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    " 702 的工具解析器逐个读取直接组件；四个参数作为同级 JSON 字段声明。
    TYPES: BEGIN OF ty_input,
             object_type TYPE string,
             object_name TYPE string,
             package_name TYPE string,
             source_intent TYPE string,
           END OF ty_input.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_get_obj_info IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'GET_OBJECT_INFO'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Resolve one exact active ABAP source object, its repository owner and package. '
      && 'Use source_intent to indicate what the user wants to know about this single object.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'object_name'. desc-description = 'Exact name. Methods require CLASS=>METHOD or CLASS=>INTERFACE~METHOD.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_type'. desc-description = 'PROG, INCL, CLAS, INTF, METH, FUNC or empty string for automatic resolution.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'package_name'. desc-description = 'Exact package only. Use an empty string for unrestricted package scope.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'source_intent'.
    desc-description = 'OVERVIEW for a brief introduction or purpose. IMPLEMENTATION for program or class analysis, including a general analysis with no specific angle, execution flow, or business rules. '
      && 'Leave empty for metadata only, full source, explicit line ranges, multiple targets, or a specialized analysis.'.
    APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.
  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_repository=>ty_info_result.
    DATA lookup TYPE zcl_ai_repository=>ty_info_input.
    FIELD-SYMBOLS <input> TYPE any.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED AND cl_abap_typedescr=>describe_by_data( <input> )->kind = cl_abap_typedescr=>kind_struct.
      " 会话解释 source_intent。仓库只接收查询键，也兼容直接传入原有三字段结构的调用方。
      MOVE-CORRESPONDING <input> TO lookup.
      output->* = NEW zcl_ai_repository( )->get_object_info( lookup ).
    ELSE.
      output->status = 'INVALID_INPUT'. output->message = 'Missing object lookup arguments.'.
    ENDIF.
    result-name = 'GET_OBJECT_INFO'. result-tool_call_id = tool_call_id. result-data = output.
    last_result = result.
  ENDMETHOD.
  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.

