REPORT zai_reuse_dispatch.

START-OF-SELECTION.
  IF sy-batch <> abap_true OR zcl_ai_reuse_requests=>is_reviewer( ) = abap_false.
    WRITE / 'ZAI 通知派送须由获准的 ABAP 后台账号执行。'.
    RETURN.
  ENDIF.
  DATA(recorded) = zcl_ai_reuse_requests=>dispatch( ).
  WRITE / |AstrBot 已接收 { recorded } 项通知请求。|.
