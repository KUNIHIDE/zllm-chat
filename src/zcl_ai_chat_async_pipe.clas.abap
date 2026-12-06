CLASS zcl_ai_chat_async_pipe DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_call,
             id TYPE string,
             name TYPE string,
             arguments_json TYPE string,
           END OF ty_call,
           BEGIN OF ty_message,
             role TYPE string,
             name TYPE string,
             content TYPE string,
             tool_call_id TYPE string,
             tool_calls TYPE STANDARD TABLE OF ty_call WITH EMPTY KEY,
           END OF ty_message,
           ty_messages TYPE STANDARD TABLE OF ty_message WITH EMPTY KEY,
           BEGIN OF ty_request,
             prompt TYPE string,
             resume_of_request TYPE sysuuid_c32,
             image_mime TYPE string,
             image_context TYPE string,
             snapshot_json TYPE string,
             selected_skills TYPE STANDARD TABLE OF string WITH EMPTY KEY,
             skill_snapshot_json TYPE string,
           END OF ty_request,
           BEGIN OF ty_result,
             request_id TYPE sysuuid_c32,
             messages TYPE ty_messages,
             snapshot_json TYPE string,
             registered_tools TYPE string,
             error TYPE string,
             skill_notice TYPE string,
             image_context TYPE string,
             image_consumed TYPE abap_bool,
             paused TYPE abap_bool,
           END OF ty_result,
           BEGIN OF ty_progress,
             phase TYPE c LENGTH 8,
             updated_at TYPE timestampl,
             round_number TYPE i,
             tool_name TYPE string,
           END OF ty_progress.

    CLASS-METHODS encode_request IMPORTING request TYPE ty_request RETURNING VALUE(payload) TYPE xstring.
    CLASS-METHODS decode_request IMPORTING payload TYPE xstring RETURNING VALUE(request) TYPE ty_request.
    CLASS-METHODS encode_result IMPORTING result TYPE ty_result RETURNING VALUE(payload) TYPE xstring.
    CLASS-METHODS decode_result IMPORTING payload TYPE xstring RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS wire_messages IMPORTING messages TYPE zllm_msgs RETURNING VALUE(result) TYPE ty_messages.
    CLASS-METHODS display_messages IMPORTING messages TYPE ty_messages RETURNING VALUE(result) TYPE zllm_msgs.
    CLASS-METHODS valid_request_id IMPORTING request_id TYPE sysuuid_c32 RETURNING VALUE(valid) TYPE abap_bool.
    CLASS-METHODS publish_progress IMPORTING request_id TYPE sysuuid_c32 phase TYPE string
                                             round_number TYPE i DEFAULT 0 tool_name TYPE string OPTIONAL.
    CLASS-METHODS read_progress IMPORTING request_id TYPE sysuuid_c32 RETURNING VALUE(progress) TYPE ty_progress.
    CLASS-METHODS clear_progress IMPORTING request_id TYPE sysuuid_c32.
    CLASS-METHODS seal_skill_snapshot IMPORTING request_id TYPE sysuuid_c32 skill_snapshot_json TYPE string snapshot_json TYPE string OPTIONAL
                                     RETURNING VALUE(valid) TYPE abap_bool.
    CLASS-METHODS consume_skill_snapshot IMPORTING request_id TYPE sysuuid_c32 skill_snapshot_json TYPE string snapshot_json TYPE string OPTIONAL
                                        RETURNING VALUE(valid) TYPE abap_bool.
    CLASS-METHODS clear_skill_snapshot IMPORTING request_id TYPE sysuuid_c32.
    CLASS-METHODS set_worker_context.
    CLASS-METHODS effective_tcode RETURNING VALUE(result) TYPE sy-tcode.

  PRIVATE SECTION.
    TYPES: BEGIN OF ty_key,
             owner TYPE syuname,
             conv_id TYPE sysuuid_c32,
           END OF ty_key,
           BEGIN OF ty_skill_seal,
             digest TYPE string,
             created_at TYPE timestampl,
           END OF ty_skill_seal.
    CLASS-DATA gv_worker_context TYPE abap_bool.
ENDCLASS.

CLASS zcl_ai_chat_async_pipe IMPLEMENTATION.
  METHOD encode_request.
    payload = cl_abap_codepage=>convert_to( source = zcl_llm_common=>to_json( data = request compress = abap_false )
                                           codepage = 'UTF-8' ).
  ENDMETHOD.

  METHOD decode_request.
    CHECK payload IS NOT INITIAL.
    DATA(json) = cl_abap_codepage=>convert_from( source = payload codepage = 'UTF-8' ).
    zcl_llm_common=>from_json( EXPORTING json = json CHANGING data = request ).
  ENDMETHOD.

  METHOD encode_result.
    payload = cl_abap_codepage=>convert_to( source = zcl_llm_common=>to_json( data = result compress = abap_false )
                                           codepage = 'UTF-8' ).
  ENDMETHOD.

  METHOD decode_result.
    CHECK payload IS NOT INITIAL.
    DATA(json) = cl_abap_codepage=>convert_from( source = payload codepage = 'UTF-8' ).
    zcl_llm_common=>from_json( EXPORTING json = json CHANGING data = result ).
  ENDMETHOD.

  METHOD wire_messages.
    LOOP AT messages ASSIGNING FIELD-SYMBOL(<source>).
      CHECK <source>-role = zif_llm_client=>role_user OR <source>-role = zif_llm_client=>role_assistant
         OR <source>-role = zif_llm_client=>role_tool.
      APPEND VALUE #( role = <source>-role name = <source>-name content = <source>-content
                      tool_call_id = <source>-tool_call_id ) TO result ASSIGNING FIELD-SYMBOL(<target>).
      LOOP AT <source>-tool_calls ASSIGNING FIELD-SYMBOL(<call>).
        APPEND VALUE #( id = <call>-id name = <call>-function-name arguments_json = <call>-function-json_response )
          TO <target>-tool_calls.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD display_messages.
    LOOP AT messages ASSIGNING FIELD-SYMBOL(<source>).
      APPEND VALUE #( role = <source>-role name = <source>-name content = <source>-content
                      tool_call_id = <source>-tool_call_id ) TO result ASSIGNING FIELD-SYMBOL(<target>).
      LOOP AT <source>-tool_calls ASSIGNING FIELD-SYMBOL(<call>).
        APPEND VALUE #( id = <call>-id function-name = <call>-name function-json_response = <call>-arguments_json )
          TO <target>-tool_calls.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD valid_request_id.
    FIND REGEX '^[A-Fa-f0-9]{32}$' IN request_id.
    valid = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD publish_progress.
    CHECK valid_request_id( request_id ) = abap_true.
    CHECK phase = 'IMAGE' OR phase = 'MODEL' OR phase = 'TOOLS' OR phase = 'SUMMARY'.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    DATA(progress) = VALUE ty_progress( phase = phase ).
    IF phase = 'TOOLS' AND round_number BETWEEN 1 AND 999.
      FIND REGEX '^[A-Z0-9_]{1,40}$' IN tool_name.
      IF sy-subrc = 0.
        progress-round_number = round_number.
        progress-tool_name = tool_name.
      ENDIF.
    ENDIF.
    GET TIME STAMP FIELD progress-updated_at.
    DATA row TYPE zllm_chat_hist.
    TRY.
        EXPORT progress = progress TO SHARED BUFFER zllm_chat_hist(ar) FROM row ID key.
      CATCH cx_root.
        " 进度提示可丢失，异步请求结果通过 RFC 接收。
    ENDTRY.
  ENDMETHOD.

  METHOD read_progress.
    CHECK valid_request_id( request_id ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    DATA row TYPE zllm_chat_hist.
    DATA now TYPE timestampl.
    TRY.
        IMPORT progress = progress FROM SHARED BUFFER zllm_chat_hist(ar) TO row ID key.
        IF sy-subrc <> 0 OR progress-updated_at IS INITIAL. CLEAR progress. RETURN. ENDIF.
        GET TIME STAMP FIELD now.
        IF cl_abap_tstmp=>subtract( tstmp1 = now tstmp2 = progress-updated_at ) > 600.
          CLEAR progress.
        ENDIF.
      CATCH cx_root.
        CLEAR progress.
    ENDTRY.
  ENDMETHOD.

  METHOD clear_progress.
    CHECK valid_request_id( request_id ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    TRY.
        DELETE FROM SHARED BUFFER zllm_chat_hist(ar) ID key.
      CATCH cx_root.
    ENDTRY.
  ENDMETHOD.

  METHOD seal_skill_snapshot.
    CHECK valid_request_id( request_id ) = abap_true AND skill_snapshot_json IS NOT INITIAL.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    DATA seal TYPE ty_skill_seal.
    DATA row TYPE zllm_chat_hist.
    TRY.
        DATA(sealed_text) = |{ strlen( skill_snapshot_json ) }:{ skill_snapshot_json }{ snapshot_json }|.
        cl_abap_message_digest=>calculate_hash_for_char( EXPORTING if_algorithm = 'SHA256' if_data = sealed_text
          IMPORTING ef_hashstring = seal-digest ).
        CHECK seal-digest IS NOT INITIAL.
        GET TIME STAMP FIELD seal-created_at.
        " 共享区只保存快照摘要，技能正文仍随调用方的私有 RFC 请求传递。
        EXPORT seal = seal TO SHARED BUFFER zllm_chat_hist(sk) FROM row ID key.
        valid = boolc( sy-subrc = 0 ).
      CATCH cx_root.
        CLEAR valid.
    ENDTRY.
  ENDMETHOD.

  METHOD consume_skill_snapshot.
    CHECK valid_request_id( request_id ) = abap_true AND skill_snapshot_json IS NOT INITIAL.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    DATA seal TYPE ty_skill_seal.
    DATA digest TYPE string.
    DATA row TYPE zllm_chat_hist.
    TRY.
        IMPORT seal = seal FROM SHARED BUFFER zllm_chat_hist(sk) TO row ID key.
        CHECK sy-subrc = 0 AND seal-digest IS NOT INITIAL AND seal-created_at IS NOT INITIAL.
        DATA now TYPE timestampl.
        GET TIME STAMP FIELD now.
        DATA(age) = cl_abap_tstmp=>subtract( tstmp1 = now tstmp2 = seal-created_at ).
        CHECK age BETWEEN 0 AND 600.
        DATA(sealed_text) = |{ strlen( skill_snapshot_json ) }:{ skill_snapshot_json }{ snapshot_json }|.
        cl_abap_message_digest=>calculate_hash_for_char( EXPORTING if_algorithm = 'SHA256' if_data = sealed_text
          IMPORTING ef_hashstring = digest ).
        CHECK digest = seal-digest.
        DELETE FROM SHARED BUFFER zllm_chat_hist(sk) ID key.
        valid = boolc( sy-subrc = 0 ).
      CATCH cx_root.
        CLEAR valid.
    ENDTRY.
  ENDMETHOD.

  METHOD clear_skill_snapshot.
    CHECK valid_request_id( request_id ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    TRY.
        DELETE FROM SHARED BUFFER zllm_chat_hist(sk) ID key.
      CATCH cx_root.
    ENDTRY.
  ENDMETHOD.

  METHOD set_worker_context.
    gv_worker_context = abap_true.
  ENDMETHOD.

  METHOD effective_tcode.
    result = sy-tcode.
    IF gv_worker_context = abap_true. result = 'ZAI'. ENDIF.
  ENDMETHOD.
ENDCLASS.
