CLASS lcl_astrbot_http DEFINITION FINAL.
  PUBLIC SECTION.
    INTERFACES zif_llm_http_client_wrapper.
    METHODS constructor IMPORTING destination TYPE rfcdest.
  PRIVATE SECTION.
    DATA mv_destination TYPE rfcdest.
    DATA mv_path TYPE string.
ENDCLASS.
