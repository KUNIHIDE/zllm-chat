CLASS zcl_ai_access_audit DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CLASS-METHODS record IMPORTING tool_name TYPE string target_user TYPE syuname OPTIONAL resource TYPE string OPTIONAL
      request_id TYPE string turn_id TYPE string OPTIONAL decision TYPE string RETURNING VALUE(saved) TYPE abap_bool.
ENDCLASS.

CLASS zcl_ai_access_audit IMPLEMENTATION.
  METHOD record.
    " 连接名由服务固定。只提交本条审计，调用方的会话、技能和其他业务更改仍可回滚。
    CONSTANTS audit_connection TYPE dbcon_name VALUE 'R/3*ZAITOOLAUDIT'.
    DATA entry TYPE zai_tool_audit.
    TRY.
        FIND REGEX '^[A-Z][A-Z0-9_]{0,31}$' IN tool_name.
        CHECK sy-subrc = 0.
        FIND REGEX '^[A-Z][A-Z0-9_]{0,39}$' IN decision.
        CHECK sy-subrc = 0.
        IF resource IS NOT INITIAL.
          " 账号明细的对象名称应可供审计复核。其他业务资源仅保留指纹。
          IF tool_name = 'READ_USER_AUTH_OBJECTS'.
            FIND REGEX '^[A-Z0-9_/]{1,10}$' IN resource.
            CHECK sy-subrc = 0.
            entry-resource_id = resource.
          ELSE.
            cl_abap_message_digest=>calculate_hash_for_char( EXPORTING if_algorithm = 'SHA256' if_data = resource
              IMPORTING ef_hashstring = DATA(resource_hash) ).
            entry-resource_id = to_lower( resource_hash ).
          ENDIF.
        ENDIF.
        entry-mandt = sy-mandt. entry-actor = sy-uname.
        entry-tool_name = tool_name. entry-target_user = target_user. entry-decision = decision.
        entry-event_id = cl_system_uuid=>create_uuid_c32_static( ).
        GET TIME STAMP FIELD entry-observed_at.
        IF request_id IS NOT INITIAL.
          cl_abap_message_digest=>calculate_hash_for_char( EXPORTING if_algorithm = 'SHA256' if_data = request_id
            IMPORTING ef_hashstring = DATA(request_hash) ).
          entry-request_hash = to_lower( request_hash ).
        ENDIF.
        IF turn_id IS NOT INITIAL.
          cl_abap_message_digest=>calculate_hash_for_char( EXPORTING if_algorithm = 'SHA256' if_data = turn_id
            IMPORTING ef_hashstring = DATA(turn_hash) ).
          entry-turn_hash = to_lower( turn_hash ).
        ENDIF.
        INSERT zai_tool_audit CONNECTION (audit_connection) FROM entry.
        IF sy-subrc <> 0.
          ROLLBACK CONNECTION (audit_connection).
          RETURN.
        ENDIF.
        COMMIT CONNECTION (audit_connection).
        saved = abap_true.
      CATCH cx_root.
        TRY.
            ROLLBACK CONNECTION (audit_connection).
          CATCH cx_root.
            " 审计故障返回失败，调用方决定是否中止数据交付。
        ENDTRY.
    ENDTRY.
  ENDMETHOD.
ENDCLASS.
