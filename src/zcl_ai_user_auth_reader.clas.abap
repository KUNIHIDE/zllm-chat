CLASS zcl_ai_user_auth_reader DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             mode TYPE string,
             username TYPE string,
             object_name TYPE string,
             page_offset TYPE i,
             page_size TYPE i,
           END OF ty_input,
           BEGIN OF ty_object,
             object_name TYPE xuobject,
             description TYPE string,
             language TYPE sylangu,
             page_position TYPE i,
           END OF ty_object,
           BEGIN OF ty_value,
             instance TYPE string,
             field_name TYPE string,
             low TYPE string,
             high TYPE string,
           END OF ty_value,
           BEGIN OF ty_result,
             status TYPE string,
             message TYPE string,
             username TYPE syuname,
             client TYPE mandt,
             observed_at TYPE timestampl,
             evidence_source TYPE string,
             object_name TYPE xuobject,
             page_unit TYPE string,
             configuration_complete TYPE abap_bool,
             next_offset TYPE i,
             more TYPE abap_bool,
             objects TYPE STANDARD TABLE OF ty_object WITH EMPTY KEY,
             incomplete_objects TYPE STANDARD TABLE OF ty_object WITH EMPTY KEY,
             auth_values TYPE STANDARD TABLE OF ty_value WITH EMPTY KEY,
           END OF ty_result.
    CLASS-METHODS read IMPORTING input TYPE ty_input request_id TYPE string OPTIONAL
                       RETURNING VALUE(result) TYPE ty_result.
  PRIVATE SECTION.
    TYPES ty_values TYPE STANDARD TABLE OF usvalues WITH EMPTY KEY.
    TYPES ty_names TYPE SORTED TABLE OF xuobject WITH UNIQUE KEY table_line.
    CLASS-METHODS can_inspect IMPORTING target TYPE syuname RETURNING VALUE(ok) TYPE abap_bool.
    CLASS-METHODS configuration IMPORTING target TYPE syuname obj TYPE xuobject
                                EXPORTING rows TYPE ty_values incomplete TYPE ty_names status TYPE string.
    CLASS-METHODS facts IMPORTING target TYPE syuname obj TYPE xuobject first TYPE i size TYPE i
                        RETURNING VALUE(result) TYPE ty_result.
ENDCLASS.

CLASS zcl_ai_user_auth_reader IMPLEMENTATION.
  METHOD read.
    DATA mode TYPE string.
    DATA target TYPE syuname.
    DATA obj TYPE xuobject.
    mode = to_upper( condense( input-mode ) ).
    IF mode IS INITIAL. mode = 'LIST'. ENDIF.
    DATA(user_text) = to_upper( condense( input-username ) ).
    DATA(obj_text) = to_upper( condense( input-object_name ) ).
    result-status = 'INVALID_INPUT'.
    IF ( mode <> 'LIST' AND mode <> 'DETAIL' ) OR
       ( mode = 'LIST' AND obj_text IS NOT INITIAL ) OR
       ( mode = 'DETAIL' AND obj_text IS INITIAL ).
      result-message = 'Use LIST without an object name or DETAIL with one exact object.'.
      RETURN.
    ENDIF.
    IF strlen( user_text ) > 12 OR ( user_text CA '*+?% ' AND user_text <> 'SAP*' ).
      result-message = 'Specify one exact SAP account.'.
      RETURN.
    ENDIF.
    IF user_text IS NOT INITIAL.
      FIND REGEX '[[:cntrl:]]' IN user_text.
      IF sy-subrc = 0. result-message = 'Invalid SAP account name.'. RETURN. ENDIF.
    ENDIF.
    IF strlen( obj_text ) > 10 OR ( obj_text IS NOT INITIAL AND obj_text CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/' ).
      result-message = 'Specify the exact technical name of an authorization object.'.
      RETURN.
    ENDIF.
    IF input-page_offset < 0 OR input-page_offset > 2147483500 OR input-page_size < 0 OR input-page_size > 50.
      result-message = 'Invalid page offset or size. Use the next offset and a page size of at most 50.'.
      RETURN.
    ENDIF.
    target = COND #( WHEN user_text IS INITIAL THEN sy-uname ELSE user_text ).
    obj = obj_text.
    DATA(size) = COND i( WHEN input-page_size = 0 THEN 20 ELSE input-page_size ).
    CLEAR result.
    TRY.
        IF target <> sy-uname AND can_inspect( target ) = abap_false.
          result-status = 'AUTHORIZATION_DENIED'.
        ELSE.
          result = facts( target = target obj = obj first = input-page_offset size = size ).
          result-username = target.
          result-client = sy-mandt.
          GET TIME STAMP FIELD result-observed_at.
        ENDIF.
      CATCH cx_root.
        CLEAR result.
        result-status = 'EVIDENCE_UNAVAILABLE'.
        result-message = 'Account authorization evidence could not be read.'.
    ENDTRY.
    IF result-status = 'AUTHORIZATION_DENIED'.
      CLEAR result.
      result-status = 'AUTHORIZATION_DENIED'.
      result-message = 'This account authorization query is unavailable.'.
    ENDIF.
    IF target <> sy-uname.
      " 审计只保存准确目标、对象和决定，不保存实例与字段内容。
      DATA saved TYPE abap_bool.
      TRY.
          saved = zcl_ai_access_audit=>record( tool_name = 'READ_USER_AUTH_OBJECTS' target_user = target
            resource = CONV string( obj ) request_id = request_id decision = result-status ).
        CATCH cx_root.
          CLEAR saved.
      ENDTRY.
      IF saved = abap_false AND result-status <> 'AUTHORIZATION_DENIED'.
        CLEAR result.
        result-status = 'AUDIT_UNAVAILABLE'.
        result-message = 'The cross-account query could not be audited.'.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD can_inspect.
    CHECK zcl_ai_tool_catalog=>is_admin( ) = abap_true.
    CONSTANTS auth_object TYPE xuobject VALUE 'S_USER_GRP'.
    DATA obj TYPE xuobject.
    DATA flag TYPE usobx_c-okflag.
    DATA user_group TYPE usr02-class.
    SELECT SINGLE objct FROM tobj INTO obj WHERE objct = auth_object.
    CHECK sy-subrc = 0.
    SELECT SINGLE objct FROM tobj_off INTO obj WHERE objct = auth_object.
    CHECK sy-subrc <> 0.
    DATA(tcode) = zcl_ai_chat_async_pipe=>effective_tcode( ).
    IF tcode IS NOT INITIAL.
      SELECT SINGLE okflag FROM usobx_c INTO flag
        WHERE name = tcode AND type = 'TR' AND object = auth_object.
      IF sy-subrc <> 0 OR flag IS INITIAL OR flag = 'U'.
        CLEAR flag.
        SELECT SINGLE okflag FROM usobx INTO flag
          WHERE name = tcode AND type = 'TR' AND object = auth_object.
      ENDIF.
      CHECK flag <> 'N'.
    ENDIF.
    " 仅在服务端查取判权所需的用户组，拒绝时对外使用同一回执。
    SELECT SINGLE class FROM usr02 INTO user_group WHERE bname = target.
    CHECK sy-subrc = 0.
    AUTHORITY-CHECK OBJECT 'S_USER_GRP' ID 'CLASS' FIELD user_group ID 'ACTVT' FIELD '03'.
    CHECK sy-subrc = 0.
    " 同时遵守标准用户显示入口在当前系统中的许可，业务数据和消息均不送给模型。
    DATA messages TYPE STANDARD TABLE OF bapiret2.
    CALL FUNCTION 'BAPI_USER_GET_DETAIL'
      EXPORTING username = target cache_results = abap_false TABLES return = messages.
    LOOP AT messages TRANSPORTING NO FIELDS WHERE type = 'A' OR type = 'E' OR type = 'X' OR type = 'W'.
      RETURN.
    ENDLOOP.
    ok = abap_true.
  ENDMETHOD.

  METHOD facts.
    DATA rows TYPE ty_values.
    DATA incomplete TYPE ty_names.
    configuration( EXPORTING target = target obj = obj IMPORTING rows = rows incomplete = incomplete status = result-status ).
    IF result-status <> 'OK'.
      result-message = 'Current assigned authorization configuration could not be completely resolved.'.
      RETURN.
    ENDIF.
    result-evidence_source = 'CURRENT_USER_MASTER_ASSIGNED_AUTHORIZATIONS'.
    result-object_name = obj.
    DATA(first_row) = first + 1.
    DATA(last_row) = first + size.
    DATA total TYPE i.
    result-configuration_complete = boolc( incomplete IS INITIAL ).
    IF obj IS INITIAL.
      result-page_unit = 'OBJECT'.
      DATA(names) = incomplete.
      LOOP AT rows ASSIGNING FIELD-SYMBOL(<value>). INSERT <value>-objct INTO TABLE names. ENDLOOP.
      total = lines( names ).
      DATA page TYPE STANDARD TABLE OF ty_object WITH EMPTY KEY.
      LOOP AT names INTO DATA(name) FROM first_row TO last_row.
        APPEND VALUE #( object_name = name page_position = sy-tabix ) TO page.
      ENDLOOP.
      IF page IS NOT INITIAL.
        " 只读取当前页的中文标签。缺翻译时保留技术名。
        TYPES: BEGIN OF ty_label, object TYPE tobjt-object, ttext TYPE tobjt-ttext, END OF ty_label.
        DATA labels TYPE STANDARD TABLE OF ty_label WITH EMPTY KEY.
        SELECT object ttext FROM tobjt INTO TABLE labels
          FOR ALL ENTRIES IN page WHERE object = page-object_name AND langu = '1'.
        SORT labels BY object.
        LOOP AT page ASSIGNING FIELD-SYMBOL(<object>).
          READ TABLE labels INTO DATA(label) WITH KEY object = <object>-object_name BINARY SEARCH.
          IF sy-subrc = 0.
            <object>-description = label-ttext. <object>-language = '1'.
          ENDIF.
          IF line_exists( incomplete[ table_line = <object>-object_name ] ).
            APPEND <object> TO result-incomplete_objects.
          ELSE.
            APPEND <object> TO result-objects.
          ENDIF.
        ENDLOOP.
      ENDIF.
    ELSE.
      result-page_unit = 'INSTANCE_FIELD_VALUE'.
      SORT rows BY objct auth field von bis.
      DELETE ADJACENT DUPLICATES FROM rows COMPARING objct auth field von bis.
      total = lines( rows ).
      LOOP AT rows INTO DATA(row) FROM first_row TO last_row.
        APPEND VALUE #( instance = row-auth field_name = row-field low = row-von high = row-bis )
          TO result-auth_values.
      ENDLOOP.
    ENDIF.
    result-more = boolc( total > last_row ).
    IF result-more = abap_true. result-next_offset = last_row. ENDIF.
    IF incomplete IS NOT INITIAL.
      result-status = 'PARTIAL_CONFIGURATION'.
      result-message = 'Some assigned instances lack active field values. LIST separates affected objects in incomplete_objects; '
        && 'DETAIL only returns verified instances. Missing values do not grant access. Dialog buffer not verified.'.
    ELSEIF total = 0.
      result-status = 'NO_ASSIGNED_OBJECT'.
      result-message = 'No matching authorization was found in the current assigned configuration.'.
    ELSEIF first >= total.
      result-status = 'END_OF_LIST'.
      result-message = 'This offset is beyond the last row of the current result.'.
    ELSE.
      result-message = 'Assigned configuration at read time. The active buffer of a dialog session and access to individual business records are unverified.'.
    ENDIF.
  ENDMETHOD.

  METHOD configuration.
    DATA profiles TYPE STANDARD TABLE OF xuprofile WITH DEFAULT KEY.
    DATA assigned TYPE user1_auth.
    DATA users TYPE RANGE OF syuname.
    DATA ref_user TYPE usrefus-refuser.
    DATA found TYPE usr02-bname.
    CLEAR: rows, incomplete, status.
    SELECT SINGLE bname FROM usr02 INTO found WHERE bname = target.
    IF sy-subrc <> 0. status = 'AUTHORIZATION_DENIED'. RETURN. ENDIF.
    APPEND VALUE #( sign = 'I' option = 'EQ' low = target ) TO users.
    " 与 SAP 标准取证口径一致，读取当前客户端的直接分配及引用用户分配。
    SELECT SINGLE refuser FROM usrefus INTO ref_user WHERE bname = target.
    IF sy-subrc = 0 AND ref_user IS NOT INITIAL AND ref_user <> target.
      SELECT SINGLE bname FROM usr02 INTO found WHERE bname = ref_user.
      IF sy-subrc <> 0. status = 'EVIDENCE_INCOMPLETE'. RETURN. ENDIF.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = ref_user ) TO users.
    ENDIF.
    SELECT DISTINCT profile FROM ust04 INTO TABLE profiles WHERE bname IN users.
    status = 'OK'.
    IF profiles IS INITIAL. RETURN. ENDIF.
    " 该标准函数逐层展开活动复合参数文件，只读 UST10C、UST10S、UST12。
    " 它没有函数组按用户和对象缓存。每次请求都能看到最新已分配配置。
    CALL FUNCTION 'AUTHORIZATION_DATA_READ_SELOBJ'
      EXPORTING client = sy-mandt sel_object = obj
      TABLES profiles = profiles CHANGING authorization = assigned
      EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0. status = 'EVIDENCE_UNAVAILABLE'. RETURN. ENDIF.
    " 标准函数将展开后的参数文件返回。缺失活动定义时不能报告完整的空清单。
    DATA active_profiles TYPE SORTED TABLE OF xuprofile WITH UNIQUE KEY table_line.
    SELECT DISTINCT profn FROM usr10 INTO TABLE active_profiles
      FOR ALL ENTRIES IN profiles WHERE profn = profiles-table_line AND aktps = 'A'.
    LOOP AT profiles INTO DATA(profile).
      READ TABLE active_profiles WITH TABLE KEY table_line = profile TRANSPORTING NO FIELDS.
      IF sy-subrc <> 0. status = 'EVIDENCE_INCOMPLETE'. RETURN. ENDIF.
    ENDLOOP.
    TYPES: BEGIN OF ty_key, objct TYPE xuobject, auth TYPE xuauth, END OF ty_key.
    DATA actual TYPE SORTED TABLE OF ty_key WITH UNIQUE KEY objct auth.
    LOOP AT assigned ASSIGNING FIELD-SYMBOL(<entry>).
      " 无命中时，标准函数返回仅填了系统和客户端的占位行。
      IF <entry>-objct IS INITIAL. CONTINUE. ENDIF.
      IF <entry>-auth IS INITIAL OR <entry>-field IS INITIAL OR
         ( obj IS NOT INITIAL AND <entry>-objct <> obj ).
        CLEAR rows. status = 'EVIDENCE_INCOMPLETE'. RETURN.
      ENDIF.
      APPEND VALUE #( objct = <entry>-objct auth = <entry>-auth field = <entry>-field
                      von = <entry>-von bis = <entry>-bis ) TO rows.
      INSERT VALUE #( objct = <entry>-objct auth = <entry>-auth ) INTO TABLE actual.
    ENDLOOP.
    " 同一活动实例已分配却没有可还原的字段，或读取期间配置变化，均留作待核实。
    DATA expected TYPE SORTED TABLE OF ty_key WITH UNIQUE KEY objct auth.
    DATA obj_filter TYPE RANGE OF xuobject.
    IF obj IS NOT INITIAL. APPEND VALUE #( sign = 'I' option = 'EQ' low = obj ) TO obj_filter. ENDIF.
    SELECT DISTINCT objct auth FROM ust10s INTO TABLE expected FOR ALL ENTRIES IN profiles
      WHERE profn = profiles-table_line AND aktps = 'A' AND objct IN obj_filter.
    LOOP AT actual INTO DATA(pair).
      " 已读实例在复核时被撤销，舍弃整次观察，避免交付过期配置。
      IF NOT line_exists( expected[ objct = pair-objct auth = pair-auth ] ).
        CLEAR rows. status = 'EVIDENCE_INCOMPLETE'. RETURN.
      ENDIF.
    ENDLOOP.
    LOOP AT expected INTO pair.
      IF NOT line_exists( actual[ objct = pair-objct auth = pair-auth ] ).
        INSERT pair-objct INTO TABLE incomplete.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.
