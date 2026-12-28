CLASS lcl_astrbot_http DEFINITION FINAL.
  PUBLIC SECTION.
    INTERFACES zif_llm_http_client_wrapper.
    METHODS constructor IMPORTING destination TYPE rfcdest.
    METHODS cancel_task IMPORTING id TYPE sysuuid_c32 RETURNING VALUE(canceled) TYPE abap_bool.
    METHODS recover_task IMPORTING id TYPE sysuuid_c32 EXPORTING answer TYPE string reason TYPE string.
  PRIVATE SECTION.
    CONSTANTS gc_model_path TYPE string VALUE '/api/v1/webhooks/platforms/zllm-chat-model'.
    CONSTANTS gc_task_path TYPE string VALUE '/api/v1/webhooks/platforms/zllm-chat-deep'.
    DATA mv_destination TYPE rfcdest.
    DATA mv_path TYPE string.
    METHODS post IMPORTING path TYPE string body TYPE string timeout TYPE i DEFAULT 100
      RETURNING VALUE(response) TYPE zif_llm_http_client_wrapper=>response.
    METHODS deep_step IMPORTING request TYPE string id TYPE sysuuid_c32 rounds TYPE i calls TYPE i resume TYPE abap_bool
      RETURNING VALUE(response) TYPE zif_llm_http_client_wrapper=>response.
ENDCLASS.
