CLASS zcl_ai_transport_reader DEFINITION PUBLIC CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             request_id TYPE string, max_tasks TYPE i, max_objects TYPE i,
           END OF ty_input,
           BEGIN OF ty_header,
             request_id TYPE string, parent_id TYPE string, owner TYPE string, category TYPE string,
             status_code TYPE string, target_system TYPE string, description TYPE string,
           END OF ty_header, ty_tasks TYPE STANDARD TABLE OF ty_header WITH EMPTY KEY,
           BEGIN OF ty_object,
             position TYPE i, pgmid TYPE string, object_type TYPE string, object_name TYPE string,
           END OF ty_object, ty_objects TYPE STANDARD TABLE OF ty_object WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string, message TYPE string, header TYPE ty_header, tasks TYPE ty_tasks, more_tasks TYPE abap_bool,
             objects TYPE ty_objects, more_objects TYPE abap_bool,
           END OF ty_result.
    METHODS read IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
  PROTECTED SECTION.
    METHODS read_header IMPORTING id TYPE trkorr EXPORTING state TYPE string header TYPE ty_header.
  PRIVATE SECTION.
    METHODS object_visible IMPORTING entry TYPE e071 RETURNING VALUE(allowed) TYPE abap_bool.
ENDCLASS.

CLASS zcl_ai_transport_reader IMPLEMENTATION.
  METHOD read_header.
    DATA req TYPE trwbo_request.
    CLEAR header.
    " TR_READ_REQUEST 先执行 CTS 显示权限检查，再读头和短文本。只请求所需分段。
    CALL FUNCTION 'TR_READ_REQUEST' EXPORTING iv_trkorr = id iv_read_e070 = abap_true iv_read_e07t = abap_true
      CHANGING cs_request = req EXCEPTIONS no_authorization = 1 error_occured = 2 OTHERS = 3.
    CASE sy-subrc.
      WHEN 0.
        state = 'OK'.
        header = VALUE #( request_id = req-h-trkorr parent_id = req-h-strkorr owner = req-h-as4user
          category = req-h-trfunction status_code = req-h-trstatus target_system = req-h-tarsystem description = req-h-as4text ).
      WHEN 1. state = 'NO_AUTHORITY'.
      WHEN OTHERS.
        IF sy-msgid = 'TR' AND sy-msgno = '806'. state = 'NO_AUTHORITY'. ELSE. state = 'UNAVAILABLE'. ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD object_visible.
    " 无法解析所有者的子对象不能经传输清单披露；已删除的目录对象同样跳过。
    IF entry-pgmid = 'R3TR' AND strlen( entry-obj_name ) <= 40.
      allowed = zcl_ai_repository=>may_read_directory( kind = entry-object name = CONV #( entry-obj_name ) ).
    ELSEIF entry-pgmid = 'LIMU' AND entry-object = 'REPS' AND strlen( entry-obj_name ) <= 40.
      allowed = zcl_ai_repository=>may_read_program( CONV #( entry-obj_name ) ).
    ENDIF.
  ENDMETHOD.

  METHOD read.
    DATA: task_ids TYPE STANDARD TABLE OF trkorr WITH EMPTY KEY, obj_rows TYPE STANDARD TABLE OF e071 WITH EMPTY KEY.
    result-status = 'INVALID_INPUT'.
    DATA(key) = to_upper( input-request_id ).
    IF key IS INITIAL OR strlen( key ) > 20 OR key CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-'
       OR input-max_tasks < 0 OR input-max_tasks > 50 OR input-max_objects < 0 OR input-max_objects > 100.
      result-message = 'Use an exact CTS request or task ID; max_tasks 0-50, max_objects 0-100.'. RETURN.
    ENDIF.
    DATA(id) = CONV trkorr( key ).
    read_header( EXPORTING id = id IMPORTING state = result-status header = result-header ).
    IF result-status <> 'OK'. RETURN. ENDIF.
    IF result-header-parent_id IS NOT INITIAL.
      read_header( EXPORTING id = CONV #( result-header-parent_id )
        IMPORTING state = DATA(parent_state) ).
      IF parent_state <> 'OK'. CLEAR result-header-parent_id. ENDIF.
    ENDIF.
    DATA(task_limit) = input-max_tasks. IF task_limit = 0. task_limit = 10. ENDIF.
    DATA(obj_limit) = input-max_objects. IF obj_limit = 0. obj_limit = 20. ENDIF.
    IF result-header-parent_id IS INITIAL AND parent_state IS INITIAL.
      SELECT trkorr INTO TABLE task_ids UP TO 201 ROWS FROM e070 WHERE strkorr = id ORDER BY trkorr.
      LOOP AT task_ids INTO DATA(task_id).
        IF sy-tabix > 200. result-status = 'PARTIAL'. EXIT. ENDIF.
        DATA: task TYPE ty_header, state TYPE string.
        read_header( EXPORTING id = task_id IMPORTING state = state header = task ).
        IF state = 'NO_AUTHORITY'. CONTINUE. ENDIF.
        IF state <> 'OK' OR task-parent_id <> id. result-status = 'PARTIAL'. CONTINUE. ENDIF.
        IF lines( result-tasks ) = task_limit. result-more_tasks = abap_true. EXIT. ENDIF.
        APPEND task TO result-tasks.
      ENDLOOP.
    ENDIF.
    " 按当前位置读取该请求或任务自身的 E071。任务的对象由其任务号查询。
    SELECT as4pos pgmid object obj_name INTO CORRESPONDING FIELDS OF TABLE obj_rows UP TO 1001 ROWS
      FROM e071 WHERE trkorr = id ORDER BY as4pos.
    LOOP AT obj_rows INTO DATA(obj).
      IF sy-tabix > 1000. result-status = 'PARTIAL'. EXIT. ENDIF.
      CHECK object_visible( obj ) = abap_true.
      IF lines( result-objects ) = obj_limit. result-more_objects = abap_true. EXIT. ENDIF.
      APPEND VALUE #( position = obj-as4pos pgmid = obj-pgmid object_type = obj-object object_name = obj-obj_name ) TO result-objects.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.

