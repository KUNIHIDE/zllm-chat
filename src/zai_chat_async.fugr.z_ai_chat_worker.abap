FUNCTION z_ai_chat_worker.
*"----------------------------------------------------------------------
*"*"Local Interface:
*"  IMPORTING
*"     VALUE(IV_ACTION) TYPE  CHAR10
*"     VALUE(IV_REQUEST_ID) TYPE  SYSUUID_C32
*"     VALUE(IV_PAYLOAD) TYPE  XSTRING
*"     VALUE(IV_IMAGE) TYPE  XSTRING OPTIONAL
*"  EXPORTING
*"     VALUE(EV_RESULT) TYPE  XSTRING
*"     VALUE(EV_ERROR) TYPE  STRING
*"----------------------------------------------------------------------
  lcl_chat_worker=>dispatch( EXPORTING action = iv_action request_id = iv_request_id payload = iv_payload image = iv_image
    IMPORTING result = ev_result error = ev_error ).
ENDFUNCTION.
