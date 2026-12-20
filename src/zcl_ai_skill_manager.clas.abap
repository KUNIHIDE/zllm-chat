CLASS zcl_ai_skill_manager DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CONSTANTS gc_max_bytes TYPE i VALUE 65536.
    TYPES ty_scope TYPE c LENGTH 1.
    TYPES ty_deploy_mode TYPE c LENGTH 1.
    CONSTANTS gc_scope_global TYPE ty_scope VALUE 'G'.
    CONSTANTS gc_scope_personal TYPE ty_scope VALUE 'P'.
    CONSTANTS gc_deploy_always TYPE ty_deploy_mode VALUE 'A'.
    CONSTANTS gc_deploy_matched TYPE ty_deploy_mode VALUE 'M'.
    TYPES: BEGIN OF ty_entry,
             skill_id TYPE string,
             scope TYPE ty_scope,
             owner TYPE syuname,
             name TYPE string,
             description TYPE string,
             allowed_tools TYPE string_table,
             first_tool TYPE string,
             enabled TYPE abap_bool,
             etag TYPE sysuuid_c32,
             updated_at TYPE timestampl,
             updated_by TYPE syuname,
             deploy_mode TYPE ty_deploy_mode,
             deployed_by TYPE syuname,
           END OF ty_entry,
           ty_entries TYPE STANDARD TABLE OF ty_entry WITH EMPTY KEY,
           BEGIN OF ty_property,
             key TYPE string,
             value TYPE string,
           END OF ty_property,
           ty_properties TYPE SORTED TABLE OF ty_property WITH UNIQUE KEY key,
           BEGIN OF ty_result,
             status TYPE string,
             message TYPE string,
             entry TYPE ty_entry,
             target TYPE ty_entry,
             entries TYPE ty_entries,
             more TYPE abap_bool,
             next_id TYPE string,
             markdown TYPE string,
             rules TYPE string,
             license TYPE string,
             compatibility TYPE string,
             metadata TYPE ty_properties,
           END OF ty_result.

    CLASS-METHODS can_manage RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS list IMPORTING admin TYPE abap_bool DEFAULT abap_false
      scope TYPE ty_scope DEFAULT gc_scope_global owner TYPE syuname OPTIONAL RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS search IMPORTING scope TYPE ty_scope keyword TYPE string OPTIONAL state TYPE string OPTIONAL
      after_id TYPE string OPTIONAL page_size TYPE i DEFAULT 20 admin TYPE abap_bool DEFAULT abap_false
      owner TYPE syuname OPTIONAL RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS inherits_deployed_skills RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS list_deployed RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS load IMPORTING skill_id TYPE string admin TYPE abap_bool DEFAULT abap_false
      scope TYPE ty_scope DEFAULT gc_scope_global owner TYPE syuname OPTIONAL
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS inspect_file IMPORTING filename TYPE string content TYPE xstring RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS preview IMPORTING filename TYPE string content TYPE xstring scope TYPE ty_scope DEFAULT gc_scope_global
      owner TYPE syuname OPTIONAL RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS replace IMPORTING filename TYPE string content TYPE xstring expected_etag TYPE sysuuid_c32
      scope TYPE ty_scope DEFAULT gc_scope_global owner TYPE syuname OPTIONAL confirm_deployed TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS set_enabled IMPORTING skill_id TYPE string enabled TYPE abap_bool expected_etag TYPE sysuuid_c32
      scope TYPE ty_scope DEFAULT gc_scope_global owner TYPE syuname OPTIONAL confirm_deployed TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS delete IMPORTING skill_id TYPE string expected_etag TYPE sysuuid_c32 scope TYPE ty_scope DEFAULT gc_scope_global
      owner TYPE syuname OPTIONAL confirm_deployed TYPE abap_bool DEFAULT abap_false RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS preview_publish IMPORTING skill_id TYPE string owner TYPE syuname OPTIONAL RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS publish IMPORTING skill_id TYPE string expected_source_etag TYPE sysuuid_c32 expected_target_etag TYPE sysuuid_c32
      owner TYPE syuname OPTIONAL confirm_deployed TYPE abap_bool DEFAULT abap_false RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS deploy IMPORTING skill_id TYPE string expected_etag TYPE sysuuid_c32 mode TYPE ty_deploy_mode
      RETURNING VALUE(result) TYPE ty_result.

  PRIVATE SECTION.
    CONSTANTS gc_store TYPE tabname VALUE 'ZAI_SKILL'.
    CONSTANTS gc_personal_store TYPE tabname VALUE 'ZAI_SKILL_PERSON'.
    CONSTANTS gc_admin_object TYPE xuobject VALUE 'S_TABU_NAM'.
    CONSTANTS gc_connection TYPE dbcon-con_name VALUE 'R/3*ZAISKILL'.
    CONSTANTS gc_bom TYPE x LENGTH 3 VALUE 'EFBBBF'.
    CONSTANTS gc_denied TYPE string VALUE '当前账号没有技能管理权限。'.
    CONSTANTS gc_missing TYPE string VALUE '当前客户端没有可读取的该技能。'.
    CONSTANTS gc_changed TYPE string VALUE '技能已在另一个窗口变更，请重新读取或预览后重试。'.
    CONSTANTS gc_error TYPE string VALUE '技能存储暂时不可用，请稍后重试。'.
    CONSTANTS gc_always_bytes TYPE i VALUE 65536.
    TYPES: BEGIN OF ty_header,
             skill_id TYPE zai_skill-skill_id,
             name TYPE zai_skill-name,
             description TYPE zai_skill-description,
             enabled TYPE zai_skill-enabled,
             etag TYPE zai_skill-etag,
             updated_at TYPE zai_skill-updated_at,
             updated_by TYPE zai_skill-updated_by,
             deploy_mode TYPE ty_deploy_mode,
             deployed_by TYPE syuname,
           END OF ty_header,
           ty_headers TYPE STANDARD TABLE OF ty_header WITH EMPTY KEY,
           ty_rows TYPE STANDARD TABLE OF zai_skill WITH EMPTY KEY,
           BEGIN OF ty_deploy_rules,
             tools TYPE string_table,
             first_tool TYPE string,
           END OF ty_deploy_rules.

    CLASS-METHODS can_manage_table IMPORTING table_name TYPE tabname RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS check_scope IMPORTING scope TYPE ty_scope owner TYPE syuname admin TYPE abap_bool
      EXPORTING selected_owner TYPE syuname issue TYPE ty_result.
    CLASS-METHODS find_entries IMPORTING scope TYPE ty_scope owner TYPE syuname admin TYPE abap_bool
      keyword TYPE string OPTIONAL state TYPE string OPTIONAL after_id TYPE string OPTIONAL page_size TYPE i DEFAULT 0
      deployed_only TYPE abap_bool DEFAULT abap_false RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS get_row IMPORTING scope TYPE ty_scope owner TYPE syuname skill_id TYPE zai_skill-skill_id
      EXPORTING row TYPE zai_skill found TYPE abap_bool.
    CLASS-METHODS parse_row IMPORTING row TYPE zai_skill scope TYPE ty_scope owner TYPE syuname
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS audit IMPORTING operation TYPE string scope TYPE ty_scope owner TYPE syuname skill_id TYPE string
      decision TYPE string RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS valid_id IMPORTING skill_id TYPE string RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS validate_file IMPORTING filename TYPE string content TYPE xstring legacy TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS parse_markdown IMPORTING markdown TYPE string CHANGING result TYPE ty_result.
    CLASS-METHODS parse_legacy IMPORTING markdown TYPE string CHANGING result TYPE ty_result.
    CLASS-METHODS yaml_scalar IMPORTING raw TYPE string EXPORTING decoded TYPE string error TYPE string.
    CLASS-METHODS yaml_value IMPORTING header TYPE string_table indent TYPE i raw TYPE string
      EXPORTING decoded TYPE string error TYPE string CHANGING cursor TYPE i.
    CLASS-METHODS yaml_pair IMPORTING line TYPE string EXPORTING key TYPE string raw TYPE string error TYPE string.
    CLASS-METHODS apply_tools IMPORTING declaration TYPE string CHANGING result TYPE ty_result.
    CLASS-METHODS change IMPORTING operation TYPE string skill_id TYPE string expected_etag TYPE sysuuid_c32 scope TYPE ty_scope
      owner TYPE syuname OPTIONAL entry TYPE ty_entry OPTIONAL content TYPE xstring OPTIONAL enabled TYPE abap_bool OPTIONAL
      mode TYPE ty_deploy_mode OPTIONAL confirm_deployed TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS change_locked IMPORTING operation TYPE string skill_id TYPE zai_skill-skill_id
      expected_etag TYPE sysuuid_c32 scope TYPE ty_scope owner TYPE syuname entry TYPE ty_entry content TYPE xstring
      enabled TYPE abap_bool mode TYPE ty_deploy_mode confirm_deployed TYPE abap_bool
      RETURNING VALUE(result) TYPE ty_result RAISING cx_uuid_error cx_sy_open_sql_db.
    CLASS-METHODS write_row IMPORTING operation TYPE string scope TYPE ty_scope owner TYPE syuname row TYPE zai_skill
      exists TYPE abap_bool RETURNING VALUE(success) TYPE abap_bool RAISING cx_sy_open_sql_db.
    CLASS-METHODS check_deployments IMPORTING candidate TYPE zai_skill RETURNING VALUE(result) TYPE ty_result
      RAISING cx_sy_open_sql_db.
    CLASS-METHODS merge_deployment IMPORTING entry TYPE ty_entry EXPORTING compatible TYPE abap_bool
      CHANGING rules TYPE ty_deploy_rules.
ENDCLASS.

CLASS zcl_ai_skill_manager IMPLEMENTATION.
  METHOD can_manage.
    CHECK sy-uname CP 'ABAP*'.
    result = can_manage_table( gc_store ).
  ENDMETHOD.

  METHOD can_manage_table.
    " 被全局或当前事务关闭的检查不能作为管理权限通过。
    TRY.
        DATA auth TYPE xuobject.
        DATA flag TYPE usobx_c-okflag.
        SELECT SINGLE objct FROM tobj INTO auth WHERE objct = gc_admin_object.
        IF sy-subrc <> 0. RETURN. ENDIF.
        SELECT SINGLE objct FROM tobj_off INTO auth WHERE objct = gc_admin_object.
        IF sy-subrc = 0. RETURN. ENDIF.
        IF sy-tcode IS NOT INITIAL.
          SELECT SINGLE okflag FROM usobx_c INTO flag
            WHERE name = sy-tcode AND type = 'TR' AND object = gc_admin_object.
          IF sy-subrc <> 0 OR flag IS INITIAL OR flag = 'U'.
            CLEAR flag.
            SELECT SINGLE okflag FROM usobx INTO flag
              WHERE name = sy-tcode AND type = 'TR' AND object = gc_admin_object.
          ENDIF.
          IF flag = 'N'. RETURN. ENDIF.
        ENDIF.
        AUTHORITY-CHECK OBJECT 'S_TABU_NAM' ID 'TABLE' FIELD table_name ID 'ACTVT' FIELD '02'.
        result = boolc( sy-subrc = 0 ).
      CATCH cx_root.
        CLEAR result.
    ENDTRY.
  ENDMETHOD.

  METHOD audit.
    DATA(resource) = |{ scope }:{ skill_id }|.
    result = zcl_ai_access_audit=>record( tool_name = |SKILL_{ operation }| target_user = owner
      resource = resource request_id = '' decision = decision ).
  ENDMETHOD.

  METHOD check_scope.
    CLEAR: selected_owner, issue.
    IF admin <> abap_true AND admin <> abap_false.
      issue = VALUE #( status = 'INVALID_SKILL' message = '技能管理方式无效。' ).
      RETURN.
    ENDIF.
    IF scope = gc_scope_global AND owner IS INITIAL.
      IF admin = abap_true AND can_manage( ) = abap_false.
        issue = VALUE #( status = 'NO_AUTHORITY' message = gc_denied ).
      ENDIF.
      RETURN.
    ENDIF.
    IF scope <> gc_scope_personal.
      issue = VALUE #( status = 'INVALID_SKILL' message = '请选择有效的技能来源。' ).
      RETURN.
    ENDIF.
    selected_owner = COND syuname( WHEN owner IS INITIAL THEN sy-uname ELSE owner ).
    IF selected_owner <> sy-uname.
      IF admin = abap_false OR can_manage( ) = abap_false OR can_manage_table( gc_personal_store ) = abap_false.
        audit( operation = 'OWNER' scope = scope owner = selected_owner skill_id = '' decision = 'DENIED' ).
        issue = VALUE #( status = 'NO_AUTHORITY' message = gc_denied ).
      ELSEIF audit( operation = 'OWNER' scope = scope owner = selected_owner skill_id = '' decision = 'ALLOWED' ) = abap_false.
        issue = VALUE #( status = 'ERROR' message = gc_error ).
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD list.
    result = find_entries( scope = scope owner = owner admin = admin ).
  ENDMETHOD.

  METHOD search.
    IF page_size < 1 OR page_size > 100.
      result = VALUE #( status = 'INVALID_SKILL' message = '每页技能条数应为 1 至 100。' ). RETURN.
    ENDIF.
    result = find_entries( scope = scope owner = owner admin = admin keyword = keyword state = state
      after_id = after_id page_size = page_size ).
  ENDMETHOD.

  METHOD inherits_deployed_skills.
    " 只按服务器登录账号判断当前会话是否继承全员部署。
    result = boolc( sy-uname IS NOT INITIAL AND sy-uname NP 'ABAP*' ).
  ENDMETHOD.

  METHOD list_deployed.
    result = find_entries( scope = gc_scope_global owner = space admin = abap_false deployed_only = abap_true ).
  ENDMETHOD.

  METHOD find_entries.
    check_scope( EXPORTING scope = scope owner = owner admin = admin
      IMPORTING selected_owner = DATA(user) issue = result ).
    IF result-status IS NOT INITIAL. RETURN. ENDIF.
    IF scope = gc_scope_global AND deployed_only = abap_false AND inherits_deployed_skills( ) = abap_true.
      result = VALUE #( status = 'NO_AUTHORITY' message = gc_denied ). RETURN.
    ENDIF.
    IF ( after_id IS NOT INITIAL AND valid_id( after_id ) = abap_false )
      OR ( state IS NOT INITIAL AND state <> 'ENABLED' AND state <> 'DISABLED' ) OR strlen( keyword ) > 1024.
      result = VALUE #( status = 'INVALID_SKILL' message = '技能查询条件无效。' ). RETURN.
    ENDIF.
    result-status = 'OK'.
    IF state = 'DISABLED' AND admin = abap_false. RETURN. ENDIF.
    DATA states TYPE RANGE OF zai_skill-enabled.
    IF state = 'ENABLED' OR admin = abap_false.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = abap_true ) TO states.
    ELSEIF state = 'DISABLED'.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = abap_false ) TO states.
    ENDIF.
    DATA modes TYPE RANGE OF zai_skill-deploy_mode.
    IF deployed_only = abap_true.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = gc_deploy_always ) TO modes.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = gc_deploy_matched ) TO modes.
    ENDIF.
    CONSTANTS fetch TYPE i VALUE 200.
    DATA cursor TYPE zai_skill-skill_id.
    DATA headers TYPE ty_headers.
    cursor = after_id.
    TRY.
        DO.
          IF scope = gc_scope_global.
            SELECT skill_id name description enabled etag updated_at updated_by deploy_mode deployed_by
              FROM zai_skill INTO TABLE headers UP TO fetch ROWS
              WHERE skill_id > cursor AND enabled IN states AND deploy_mode IN modes ORDER BY skill_id.
          ELSE.
            SELECT skill_id name description enabled etag updated_at updated_by
              FROM zai_skill_person INTO CORRESPONDING FIELDS OF TABLE headers UP TO fetch ROWS
              WHERE owner = user AND skill_id > cursor AND enabled IN states ORDER BY skill_id.
          ENDIF.
          LOOP AT headers INTO DATA(header).
            cursor = header-skill_id.
            IF keyword IS NOT INITIAL AND header-skill_id NS keyword AND header-name NS keyword AND header-description NS keyword.
              CONTINUE.
            ENDIF.
            IF page_size > 0 AND lines( result-entries ) = page_size.
              result-more = abap_true.
              EXIT.
            ENDIF.
            APPEND INITIAL LINE TO result-entries ASSIGNING FIELD-SYMBOL(<entry>).
            MOVE-CORRESPONDING header TO <entry>.
            <entry>-scope = scope.
            <entry>-owner = user.
            result-next_id = <entry>-skill_id.
          ENDLOOP.
          IF result-more = abap_true OR lines( headers ) < fetch. EXIT. ENDIF.
        ENDDO.
        IF result-more = abap_false. CLEAR result-next_id. ENDIF.
      CATCH cx_root.
        result = VALUE #( status = 'ERROR' message = gc_error ).
    ENDTRY.
  ENDMETHOD.

  METHOD get_row.
    CLEAR row.
    DATA(key) = skill_id.
    DATA(user) = owner.
    IF scope = gc_scope_global.
      SELECT SINGLE * FROM zai_skill INTO row WHERE skill_id = key.
      found = boolc( sy-subrc = 0 ).
    ELSE.
      SELECT SINGLE * FROM zai_skill_person INTO CORRESPONDING FIELDS OF row WHERE owner = user AND skill_id = key.
      found = boolc( sy-subrc = 0 ).
    ENDIF.
  ENDMETHOD.

  METHOD parse_row.
    result = validate_file( filename = 'SKILL.md' content = row-content legacy = boolc( scope = gc_scope_global ) ).
    IF result-status <> 'OK'.
      DATA(reason) = result-message.
      result = VALUE #( status = 'INVALID_SKILL' message = |技能「{ row-skill_id }」校验失败。{ reason }| ).
      RETURN.
    ENDIF.
    IF result-entry-skill_id <> row-skill_id OR result-entry-name <> row-name
        OR result-entry-description <> row-description OR row-etag IS INITIAL.
      result = VALUE #( status = 'INVALID_SKILL' message = '技能存档无法校验，请联系管理员重新安装。' ). RETURN.
    ENDIF.
    MOVE-CORRESPONDING row TO result-entry.
    result-entry-scope = scope.
    result-entry-owner = owner.
  ENDMETHOD.

  METHOD load.
    check_scope( EXPORTING scope = scope owner = owner admin = admin
      IMPORTING selected_owner = DATA(user) issue = result ).
    IF result-status IS NOT INITIAL. RETURN. ENDIF.
    IF valid_id( skill_id ) = abap_false.
      result = VALUE #( status = 'INVALID_SKILL' message = '技能 ID 格式无效。' ). RETURN.
    ENDIF.
    DATA key TYPE zai_skill-skill_id.
    key = skill_id.
    TRY.
        get_row( EXPORTING scope = scope owner = user skill_id = key IMPORTING row = DATA(row) found = DATA(found) ).
        IF found = abap_false OR ( admin = abap_false AND row-enabled <> abap_true )
          OR ( scope = gc_scope_global AND inherits_deployed_skills( ) = abap_true
            AND row-deploy_mode <> gc_deploy_always AND row-deploy_mode <> gc_deploy_matched ).
          result = VALUE #( status = 'NOT_FOUND' message = gc_missing ). RETURN.
        ENDIF.
        result = parse_row( row = row scope = scope owner = user ).
      CATCH cx_root.
        result = VALUE #( status = 'ERROR' message = gc_error ).
    ENDTRY.
  ENDMETHOD.

  METHOD preview.
    check_scope( EXPORTING scope = scope owner = owner admin = abap_true
      IMPORTING selected_owner = DATA(user) issue = result ).
    IF result-status IS NOT INITIAL. RETURN. ENDIF.
    result = inspect_file( filename = filename content = content ).
    IF result-status <> 'OK'. RETURN. ENDIF.
    result-entry-scope = scope.
    result-entry-owner = user.
    DATA key TYPE zai_skill-skill_id.
    key = result-entry-skill_id.
    TRY.
        get_row( EXPORTING scope = scope owner = user skill_id = key IMPORTING row = DATA(row) found = DATA(found) ).
        IF found = abap_true.
          result-entry-enabled = row-enabled.
          result-entry-etag = row-etag.
          result-entry-updated_at = row-updated_at.
          result-entry-updated_by = row-updated_by.
          result-entry-deploy_mode = row-deploy_mode.
          result-entry-deployed_by = row-deployed_by.
        ENDIF.
      CATCH cx_root.
        result = VALUE #( status = 'ERROR' message = gc_error ).
    ENDTRY.
  ENDMETHOD.

  METHOD replace.
    check_scope( EXPORTING scope = scope owner = owner admin = abap_true
      IMPORTING selected_owner = DATA(user) issue = result ).
    IF result-status IS NOT INITIAL. RETURN. ENDIF.
    DATA(validated) = inspect_file( filename = filename content = content ).
    IF validated-status <> 'OK'. result = validated. RETURN. ENDIF.
    result = change( operation = 'REPLACE' skill_id = validated-entry-skill_id expected_etag = expected_etag
      scope = scope owner = user entry = validated-entry content = content confirm_deployed = confirm_deployed ).
  ENDMETHOD.

  METHOD set_enabled.
    check_scope( EXPORTING scope = scope owner = owner admin = abap_true
      IMPORTING selected_owner = DATA(user) issue = result ).
    IF result-status IS NOT INITIAL. RETURN. ENDIF.
    IF enabled <> abap_true AND enabled <> abap_false.
      result = VALUE #( status = 'INVALID_SKILL' message = '启用状态无效。' ). RETURN.
    ENDIF.
    result = change( operation = 'ENABLE' skill_id = skill_id expected_etag = expected_etag
      scope = scope owner = user enabled = enabled confirm_deployed = confirm_deployed ).
  ENDMETHOD.

  METHOD delete.
    check_scope( EXPORTING scope = scope owner = owner admin = abap_true
      IMPORTING selected_owner = DATA(user) issue = result ).
    IF result-status IS NOT INITIAL. RETURN. ENDIF.
    result = change( operation = 'DELETE' skill_id = skill_id expected_etag = expected_etag
      scope = scope owner = user confirm_deployed = confirm_deployed ).
  ENDMETHOD.

  METHOD preview_publish.
    IF can_manage( ) = abap_false.
      result = VALUE #( status = 'NO_AUTHORITY' message = gc_denied ). RETURN.
    ENDIF.
    result = load( skill_id = skill_id scope = gc_scope_personal owner = owner admin = abap_true ).
    IF result-status <> 'OK'. RETURN. ENDIF.
    DATA key TYPE zai_skill-skill_id.
    key = skill_id.
    TRY.
        get_row( EXPORTING scope = gc_scope_global owner = space skill_id = key
          IMPORTING row = DATA(row) found = DATA(found) ).
        IF found = abap_true.
          MOVE-CORRESPONDING row TO result-target.
          result-target-scope = gc_scope_global.
        ENDIF.
      CATCH cx_root.
        result = VALUE #( status = 'ERROR' message = gc_error ).
    ENDTRY.
  ENDMETHOD.

  METHOD publish.
    IF can_manage( ) = abap_false.
      result = VALUE #( status = 'NO_AUTHORITY' message = gc_denied ). RETURN.
    ENDIF.
    check_scope( EXPORTING scope = gc_scope_personal owner = owner admin = abap_true
      IMPORTING selected_owner = DATA(user) issue = result ).
    IF result-status IS NOT INITIAL. RETURN. ENDIF.
    IF valid_id( skill_id ) = abap_false OR expected_source_etag IS INITIAL.
      result = VALUE #( status = 'INVALID_SKILL' message = '请选择已预览的个人技能。' ). RETURN.
    ENDIF.
    DATA key TYPE zai_skill-skill_id.
    key = skill_id.
    " 发布持有个人来源锁后再取得全局锁，其余路径持锁顺序一致。
    CALL FUNCTION 'ENQUEUE_EZAI_SKILL_PERS'
      EXPORTING mandt = sy-mandt owner = user skill_id = key _scope = '1'
      EXCEPTIONS foreign_lock = 1 system_failure = 2 OTHERS = 3.
    CASE sy-subrc.
      WHEN 1. result = VALUE #( status = 'CONFLICT' message = gc_changed ). RETURN.
      WHEN 2 OR 3. result = VALUE #( status = 'ERROR' message = gc_error ). RETURN.
    ENDCASE.
    TRY.
        get_row( EXPORTING scope = gc_scope_personal owner = user skill_id = key
          IMPORTING row = DATA(row) found = DATA(found) ).
        IF found = abap_false OR row-etag <> expected_source_etag.
          result = VALUE #( status = 'CONFLICT' message = gc_changed ).
        ELSE.
          result = parse_row( row = row scope = gc_scope_personal owner = user ).
          IF result-status = 'OK'.
            result = change( operation = 'PUBLISH' skill_id = skill_id expected_etag = expected_target_etag
              scope = gc_scope_global owner = user entry = result-entry content = row-content
              confirm_deployed = confirm_deployed ).
          ENDIF.
        ENDIF.
      CATCH cx_root.
        result = VALUE #( status = 'ERROR' message = gc_error ).
    ENDTRY.
    CALL FUNCTION 'DEQUEUE_EZAI_SKILL_PERS'
      EXPORTING mandt = sy-mandt owner = user skill_id = key _scope = '1' _synchron = abap_true.
  ENDMETHOD.

  METHOD deploy.
    IF can_manage( ) = abap_false.
      result = VALUE #( status = 'NO_AUTHORITY' message = gc_denied ). RETURN.
    ENDIF.
    IF mode IS NOT INITIAL AND mode <> gc_deploy_always AND mode <> gc_deploy_matched.
      result = VALUE #( status = 'INVALID_SKILL' message = '部署方式无效。' ). RETURN.
    ENDIF.
    result = change( operation = 'DEPLOY' skill_id = skill_id expected_etag = expected_etag
      scope = gc_scope_global mode = mode ).
  ENDMETHOD.

  METHOD valid_id.
    IF strlen( skill_id ) > 64. RETURN. ENDIF.
    FIND REGEX '^[a-z0-9]+(-[a-z0-9]+)*$' IN skill_id MATCH OFFSET DATA(offset) MATCH LENGTH DATA(length).
    result = boolc( sy-subrc = 0 AND offset = 0 AND length = strlen( skill_id ) ).
  ENDMETHOD.

  METHOD inspect_file.
    " 仅解析调用者提供的文件，不读取已有配置。
    result = validate_file( filename = filename content = content ).
  ENDMETHOD.

  METHOD validate_file.
    IF to_upper( filename ) <> 'SKILL.MD' OR content IS INITIAL OR xstrlen( content ) > gc_max_bytes.
      result = VALUE #( status = 'INVALID_SKILL' message = '请选择一个非空、最多 64 KiB 的 UTF-8 SKILL.md 文件。' ). RETURN.
    ENDIF.
    DATA(bytes) = content.
    IF xstrlen( bytes ) >= 3 AND bytes(3) = gc_bom. bytes = bytes+3. ENDIF.
    DATA markdown TYPE string.
    TRY.
        markdown = cl_abap_codepage=>convert_from( source = bytes codepage = 'UTF-8' ).
        " UTF-8 必须可原样重编码，替换字符不能掩盖无效输入。
        IF cl_abap_codepage=>convert_to( source = markdown codepage = 'UTF-8' ) <> bytes.
          result = VALUE #( status = 'INVALID_SKILL' message = '文件中有无效的 UTF-8 字节。' ). RETURN.
        ENDIF.
      CATCH cx_root.
        result = VALUE #( status = 'INVALID_SKILL' message = '文件中有无效的 UTF-8 字节。' ). RETURN.
    ENDTRY.
    DATA(newline) = cl_abap_char_utilities=>newline.
    REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>cr_lf IN markdown WITH newline.
    DATA(printable) = markdown.
    REPLACE ALL OCCURRENCES OF newline IN printable WITH ''.
    REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>horizontal_tab IN printable WITH ''.
    FIND REGEX '[[:cntrl:]]' IN printable.
    IF sy-subrc = 0.
      result = VALUE #( status = 'INVALID_SKILL' message = '技能文件中有不支持的控制字符。' ). RETURN.
    ENDIF.
    TRY.
        parse_markdown( EXPORTING markdown = markdown CHANGING result = result ).
      CATCH cx_root.
        result = VALUE #( status = 'INVALID_SKILL' message = '文件头无法作为受支持的 YAML 字符串映射解析。' ).
    ENDTRY.
    IF legacy = abap_true AND result-status <> 'OK'.
      " 仅对已经存储的旧文件启用旧解析器。旧格式不能通过安装预览。
      DATA old_format TYPE ty_result.
      parse_legacy( EXPORTING markdown = markdown CHANGING result = old_format ).
      IF old_format-status = 'OK'. result = old_format. ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD yaml_scalar.
    CLEAR: decoded, error.
    DATA(value) = raw.
    REPLACE ALL OCCURRENCES OF REGEX '^[[:blank:]]+|[[:blank:]]+$' IN value WITH ''.
    IF value IS INITIAL OR value(1) = '#'. RETURN. ENDIF.
    IF value(1) = '"' OR value(1) = ''''.
      " 精确匹配引号结束位置，保留引号内的冒号与井号。
      DATA size TYPE i.
      IF value(1) = ''''.
        FIND REGEX `^'([^']|'')*'` IN value MATCH LENGTH size.
      ELSE.
        FIND REGEX `^"([^"\\]|\\(["\\/bfnrt]|u[0-9A-Fa-f]{4}))*"` IN value MATCH LENGTH size.
      ENDIF.
      IF sy-subrc <> 0.
        error = '引号未闭合或转义无效。'. RETURN.
      ENDIF.
      DATA(tail) = substring( val = value off = size ).
      IF tail IS NOT INITIAL.
        FIND REGEX '^[[:blank:]]+#.*$' IN tail.
        IF sy-subrc <> 0. error = '引号结束后只允许注释。'. RETURN. ENDIF.
      ENDIF.
      IF value(1) = ''''.
        decoded = substring( val = value off = 1 len = size - 2 ).
        REPLACE ALL OCCURRENCES OF `''` IN decoded WITH `'`.
      ELSE.
        TRY.
            zcl_llm_common=>from_json( EXPORTING json = substring( val = value len = size ) CHANGING data = decoded ).
          CATCH cx_root.
            error = '双引号中的转义无效。'.
        ENDTRY.
      ENDIF.
      RETURN.
    ENDIF.
    REPLACE REGEX '[[:blank:]]+#.*$' IN value WITH ''.
    IF value IS INITIAL. RETURN. ENDIF.
    IF value(1) CA `[]{}&*!|>%@` OR value(1) = '`'.
      error = '需要字符串，不能使用集合、标签或 YAML 引用。'. RETURN.
    ENDIF.
    FIND REGEX '(^[-?:]($|[[:blank:]]))|(:($|[[:blank:]]))' IN value.
    IF sy-subrc = 0.
      error = '含有 YAML 分隔符的字符串请加引号。'. RETURN.
    ENDIF.
    FIND REGEX '^(null|~|true|false|[-+]?([0-9]+([.][0-9]*)?|[.][0-9]+)([eE][-+]?[0-9]+)?|0x[0-9a-f]+|0o[0-7]+)$'
      IN value IGNORING CASE.
    IF sy-subrc = 0.
      error = '布尔、数字和空值作为字符串时需要加引号。'. RETURN.
    ENDIF.
    decoded = value.
  ENDMETHOD.

  METHOD yaml_pair.
    CLEAR: key, raw, error.
    DATA offset TYPE i.
    DATA quoted TYPE c LENGTH 1.
    IF line IS NOT INITIAL AND ( line(1) = '"' OR line(1) = '''' ).
      quoted = line(1). offset = 1.
    ENDIF.
    WHILE offset < strlen( line ).
      DATA(next) = offset + 1.
      IF quoted IS NOT INITIAL.
        IF quoted = '"' AND line+offset(1) = '\'.
          offset = next + 1. CONTINUE.
        ENDIF.
        IF line+offset(1) = quoted.
          IF quoted = '''' AND next < strlen( line ) AND line+next(1) = ''''.
            offset = next + 1. CONTINUE.
          ENDIF.
          CLEAR quoted.
        ENDIF.
        offset = next. CONTINUE.
      ENDIF.
      IF line+offset(1) = ':' AND ( next = strlen( line ) OR line+next(1) = ` `
        OR line+next(1) = cl_abap_char_utilities=>horizontal_tab ).
        yaml_scalar( EXPORTING raw = substring( val = line len = offset ) IMPORTING decoded = key error = error ).
        IF error IS INITIAL AND key IS NOT INITIAL.
          raw = substring( val = line off = next ).
          REPLACE REGEX '^[[:blank:]]+' IN raw WITH ''.
          RETURN.
        ENDIF.
        EXIT.
      ENDIF.
      offset = next.
    ENDWHILE.
    error = '文件头需要“字段名: 值”形式的字符串映射。'.
  ENDMETHOD.

  METHOD yaml_value.
    CLEAR: decoded, error.
    DATA(init) = raw.
    DATA indicator TYPE string.
    FIND REGEX '^([|>][1-9]?[+-]?|[|>][+-][1-9])([[:blank:]]*(#.*)?)$' IN init SUBMATCHES indicator.
    DATA(block) = boolc( sy-subrc = 0 ).
    DATA literal TYPE abap_bool.
    DATA base TYPE i VALUE -1.
    DATA(buffer) = init.
    IF block = abap_true.
      literal = boolc( indicator(1) = '|' ).
      FIND REGEX '[1-9]' IN indicator MATCH OFFSET DATA(digit).
      IF sy-subrc = 0. base = indent + CONV i( indicator+digit(1) ). ENDIF.
      CLEAR buffer.
    ENDIF.
    DATA(nl) = cl_abap_char_utilities=>newline.
    DATA blanks TYPE i.
    DATA content_seen TYPE abap_bool.
    IF block <> abap_true AND init IS NOT INITIAL. content_seen = abap_true. ENDIF.
    DATA previous_indented TYPE abap_bool.
    WHILE cursor <= lines( header ).
      DATA(line) = header[ cursor ].
      FIND REGEX '^ *' IN line MATCH LENGTH DATA(spaces).
      IF spaces = strlen( line ).
        ADD 1 TO blanks. ADD 1 TO cursor. CONTINUE.
      ENDIF.
      IF spaces <= indent. EXIT. ENDIF.
      IF block = abap_true.
        IF base < 0. base = spaces. ENDIF.
        IF spaces < base. error = '多行字符串的正文缩进不一致。'. RETURN. ENDIF.
        line = substring( val = line off = base ).
      ELSE.
        line = substring( val = line off = spaces ).
        IF init IS INITIAL OR ( init(1) <> '"' AND init(1) <> '''' ).
          IF line(1) = '#'. ADD 1 TO cursor. CONTINUE. ENDIF.
          REPLACE REGEX '[[:blank:]]+#.*$' IN line WITH ''.
        ENDIF.
      ENDIF.
      DATA(more) = boolc( block = abap_true AND spaces > base ).
      IF content_seen = abap_true.
        IF literal = abap_true OR more = abap_true OR previous_indented = abap_true.
          buffer = buffer && nl.
        ELSEIF blanks = 0.
          buffer = buffer && ` `.
        ENDIF.
      ENDIF.
      IF blanks > 0. buffer = buffer && repeat( val = nl occ = blanks ). ENDIF.
      buffer = buffer && line.
      CLEAR blanks.
      previous_indented = more.
      content_seen = abap_true.
      ADD 1 TO cursor.
    ENDWHILE.
    IF block <> abap_true.
      yaml_scalar( EXPORTING raw = buffer IMPORTING decoded = decoded error = error ).
      RETURN.
    ENDIF.
    decoded = buffer.
    IF indicator CS '+'.
      IF content_seen = abap_true. ADD 1 TO blanks. ENDIF.
      decoded = decoded && repeat( val = nl occ = blanks ).
    ELSEIF indicator NS '-' AND content_seen = abap_true.
      decoded = decoded && nl.
    ENDIF.
  ENDMETHOD.

  METHOD apply_tools.
    IF declaration IS INITIAL AND result-entry-first_tool IS INITIAL. RETURN. ENDIF.
    DATA tools TYPE string_table.
    DATA(known) = zcl_ai_tool_catalog=>names( ).
    DATA(words) = declaration.
    REPLACE ALL OCCURRENCES OF REGEX '[[:space:]]+' IN words WITH ` `.
    CONDENSE words.
    IF words IS NOT INITIAL. SPLIT words AT space INTO TABLE tools. ENDIF.
    LOOP AT tools INTO DATA(tool).
      IF NOT line_exists( known[ table_line = tool ] ).
        result-message = |allowed-tools 中含有未注册的工具 { tool }。|. RETURN.
      ENDIF.
      IF line_exists( result-entry-allowed_tools[ table_line = tool ] ).
        result-message = |allowed-tools 中重复声明了工具 { tool }。|. RETURN.
      ENDIF.
      APPEND tool TO result-entry-allowed_tools.
    ENDLOOP.
    DATA(first_tool) = result-entry-first_tool.
    IF first_tool IS NOT INITIAL.
      IF NOT line_exists( known[ table_line = first_tool ] ).
        result-message = |首查工具 { first_tool } 未注册。请更新 SKILL.md 后重试。|.
      ELSEIF tools IS NOT INITIAL AND NOT line_exists( tools[ table_line = first_tool ] ).
        result-message = |首查工具 { first_tool } 不在 allowed-tools 列表中。|.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD parse_markdown.
    result = VALUE #( status = 'INVALID_SKILL' ).
    DATA lines TYPE string_table.
    DATA header TYPE string_table.
    DATA nl TYPE string.
    nl = cl_abap_char_utilities=>newline.
    SPLIT markdown AT nl INTO TABLE lines.
    READ TABLE lines INDEX 1 INTO DATA(line).
    IF sy-subrc <> 0 OR line <> '---'. result-message = '文件第一行应为 ---。'. RETURN. ENDIF.
    DATA closed TYPE abap_bool.
    DATA body_offset TYPE i VALUE 4.
    LOOP AT lines INTO line FROM 2.
      body_offset = body_offset + strlen( line ) + 1.
      IF line = '---'. closed = abap_true. EXIT. ENDIF.
      APPEND line TO header.
    ENDLOOP.
    IF closed = abap_false. result-message = '文件头缺少结束行 ---。'. RETURN. ENDIF.
    DATA main TYPE ty_properties.
    DATA in_metadata TYPE abap_bool.
    DATA map_indent TYPE i.
    DATA cursor TYPE i VALUE 1.
    WHILE cursor <= lines( header ).
      line = header[ cursor ].
      ADD 1 TO cursor.
      FIND REGEX '^ *' IN line MATCH LENGTH DATA(indent).
      IF indent = strlen( line ). CONTINUE. ENDIF.
      DATA(property) = substring( val = line off = indent ).
      IF property(1) = '#'. CONTINUE. ENDIF.
      IF property(1) = cl_abap_char_utilities=>horizontal_tab.
        result-message = 'YAML 层级缩进应使用空格。'. RETURN.
      ENDIF.
      IF indent = 0.
        CLEAR: in_metadata, map_indent.
      ELSEIF in_metadata = abap_false OR ( map_indent > 0 AND indent <> map_indent ).
        result-message = 'metadata 内各字符串键应使用同一层缩进。'. RETURN.
      ELSE.
        map_indent = indent.
      ENDIF.
      yaml_pair( EXPORTING line = property IMPORTING key = DATA(key) raw = DATA(raw) error = result-message ).
      IF result-message IS NOT INITIAL. RETURN. ENDIF.
      IF indent = 0 AND key = 'metadata'.
        IF line_exists( main[ key = key ] ). result-message = '文件头重复声明 metadata。'. RETURN. ENDIF.
        INSERT VALUE #( key = key ) INTO TABLE main.
        IF raw = '{}'. CONTINUE. ENDIF.
        IF raw IS NOT INITIAL AND raw(1) <> '#'.
          result-message = 'metadata 需按缩进列出字符串键值。'. RETURN.
        ENDIF.
        in_metadata = abap_true. CONTINUE.
      ENDIF.
      IF indent = 0 AND key <> 'name' AND key <> 'description' AND key <> 'license'
        AND key <> 'compatibility' AND key <> 'allowed-tools'.
        result-message = |不支持顶层字段 { key }。自定义字符串字段可放入 metadata。|. RETURN.
      ENDIF.
      yaml_value( EXPORTING header = header indent = indent raw = raw
        IMPORTING decoded = DATA(value) error = result-message CHANGING cursor = cursor ).
      IF result-message IS NOT INITIAL. RETURN. ENDIF.
      IF indent = 0.
        INSERT VALUE #( key = key value = value ) INTO TABLE main.
      ELSE.
        INSERT VALUE #( key = key value = value ) INTO TABLE result-metadata.
      ENDIF.
      IF sy-subrc <> 0. result-message = |文件头重复声明字段 { key }。|. RETURN. ENDIF.
    ENDWHILE.
    DATA tools TYPE string.
    LOOP AT main INTO DATA(field).
      CASE field-key.
        WHEN 'name'. result-entry-skill_id = field-value.
        WHEN 'description'. result-entry-description = field-value.
        WHEN 'license'. result-license = field-value.
        WHEN 'compatibility'.
          IF field-value IS INITIAL OR strlen( field-value ) > 500.
            result-message = 'compatibility 需要 1 至 500 个字符。'. RETURN.
          ENDIF.
          result-compatibility = field-value.
        WHEN 'allowed-tools'.
          tools = field-value.
      ENDCASE.
    ENDLOOP.
    IF valid_id( result-entry-skill_id ) = abap_false.
      result-message = 'name 需为 1 至 64 位小写字母、数字或短横线，短横线不能连续或出现在首尾。'. RETURN.
    ENDIF.
    FIND REGEX '[^[:space:]　]' IN result-entry-description.
    IF sy-subrc <> 0 OR strlen( result-entry-description ) > 1024.
      result-message = 'description 为必填用途说明，最多 1024 个字符。'. RETURN.
    ENDIF.
    result-entry-name = result-entry-skill_id.
    READ TABLE result-metadata WITH TABLE KEY key = 'zai-display-name' INTO field.
    IF sy-subrc = 0.
      FIND REGEX '[^[:space:]　]' IN field-value.
      IF sy-subrc <> 0 OR strlen( field-value ) > 80 OR field-value CA cl_abap_char_utilities=>newline.
        result-message = 'zai-display-name 须为 1 至 80 个字符的单行显示名。'. RETURN.
      ENDIF.
      result-entry-name = field-value.
    ENDIF.
    READ TABLE result-metadata WITH TABLE KEY key = 'zai-first-tool' INTO field.
    IF sy-subrc = 0.
      IF field-value IS INITIAL. result-message = 'zai-first-tool 需要一个已注册工具名。'. RETURN. ENDIF.
      result-entry-first_tool = field-value.
    ENDIF.
    apply_tools( EXPORTING declaration = tools CHANGING result = result ).
    IF result-message IS NOT INITIAL. RETURN. ENDIF.
    IF body_offset <= strlen( markdown ). result-rules = substring( val = markdown off = body_offset ). ENDIF.
    FIND REGEX '[^[:space:]　]' IN result-rules.
    IF sy-subrc <> 0. result-message = '请在文件头后填写 Markdown 技能正文。'. RETURN. ENDIF.
    result-markdown = markdown.
    result-status = 'OK'.
  ENDMETHOD.

  METHOD parse_legacy.
    result = VALUE #( status = 'INVALID_SKILL'
      message = 'SKILL.md 需要 --- 包围的 id、name、description 三个单行字段及非空正文。' ).
    DATA lines TYPE string_table.
    SPLIT markdown AT cl_abap_char_utilities=>newline INTO TABLE lines.
    READ TABLE lines INDEX 1 INTO DATA(first).
    IF sy-subrc <> 0 OR first <> `---`. RETURN. ENDIF.

    DATA metadata TYPE ty_entry.
    DATA cursor TYPE i VALUE 4.
    LOOP AT lines INTO DATA(line) FROM 2.
      cursor = cursor + strlen( line ) + 1.
      IF line = `---`.
        IF cursor >= strlen( markdown ) OR metadata-skill_id IS INITIAL OR metadata-name IS INITIAL
          OR metadata-description IS INITIAL. RETURN. ENDIF.
        DATA(rules) = substring( val = markdown off = cursor ).
        FIND REGEX '[^[:space:]　]' IN rules.
        IF sy-subrc <> 0. RETURN. ENDIF.
        result = VALUE #( status = 'OK' entry = metadata markdown = markdown rules = rules ).
        RETURN.
      ENDIF.
      DATA component TYPE string.
      DATA value TYPE string.
      FIND REGEX '^([a-z]+):[[:blank:]]*(.*)$' IN line SUBMATCHES component value.
      IF sy-subrc <> 0. RETURN. ENDIF.
      REPLACE ALL OCCURRENCES OF REGEX '^[[:space:]　]+|[[:space:]　]+$' IN value WITH ''.
      FIND REGEX '[[:cntrl:]]' IN value.
      IF sy-subrc = 0 OR value IS INITIAL. RETURN. ENDIF.
      CASE component.
        WHEN 'id'.
          IF metadata-skill_id IS NOT INITIAL OR strlen( value ) > 32 OR valid_id( value ) = abap_false.
            result-message = '技能 ID 要求小写英文字母、数字和单个分隔短横线，最长 32 字符。'. RETURN.
          ENDIF.
          metadata-skill_id = value.
        WHEN 'name'.
          IF metadata-name IS NOT INITIAL OR strlen( value ) > 80. RETURN. ENDIF.
          metadata-name = value.
        WHEN 'description'.
          IF metadata-description IS NOT INITIAL OR strlen( value ) > 200. RETURN. ENDIF.
          metadata-description = value.
        WHEN OTHERS.
          RETURN.
      ENDCASE.
    ENDLOOP.
  ENDMETHOD.

  METHOD change.
    IF valid_id( skill_id ) = abap_false.
      result = VALUE #( status = 'INVALID_SKILL' message = '技能 ID 格式无效。' ). RETURN.
    ENDIF.
    DATA key TYPE zai_skill-skill_id.
    key = skill_id.
    DATA(audited) = CONV abap_bool( boolc( scope = gc_scope_global OR owner <> sy-uname ) ).
    IF audited = abap_true AND audit( operation = operation scope = scope owner = owner skill_id = skill_id
        decision = 'ATTEMPT' ) = abap_false.
      result = VALUE #( status = 'ERROR' message = gc_error ). RETURN.
    ENDIF.
    IF scope = gc_scope_global.
      " 全局库按当前客户端串行写入，避免两项部署并发通过同一批旧规则的校验。
      CALL FUNCTION 'ENQUEUE_EZAI_SKILL'
        EXPORTING mandt = sy-mandt _scope = '1'
        EXCEPTIONS foreign_lock = 1 system_failure = 2 OTHERS = 3.
    ELSE.
      CALL FUNCTION 'ENQUEUE_EZAI_SKILL_PERS'
        EXPORTING mandt = sy-mandt owner = owner skill_id = key _scope = '1'
        EXCEPTIONS foreign_lock = 1 system_failure = 2 OTHERS = 3.
    ENDIF.
    CASE sy-subrc.
      WHEN 1. result = VALUE #( status = 'CONFLICT' message = gc_changed ). RETURN.
      WHEN 2 OR 3. result = VALUE #( status = 'ERROR' message = gc_error ). RETURN.
    ENDCASE.
    TRY.
        result = change_locked( operation = operation skill_id = key expected_etag = expected_etag scope = scope owner = owner
          entry = entry content = content enabled = enabled mode = mode confirm_deployed = confirm_deployed ).
        " 专用连接不提交当前会话和业务表的变更。
        IF result-status = 'OK'.
          COMMIT CONNECTION (gc_connection).
        ELSE.
          ROLLBACK CONNECTION (gc_connection).
        ENDIF.
      CATCH cx_root.
        result = VALUE #( status = 'ERROR' message = gc_error ).
        TRY.
            ROLLBACK CONNECTION (gc_connection).
          CATCH cx_root.
            " 连接失效时仍须释放当前技能锁。
        ENDTRY.
    ENDTRY.
    IF scope = gc_scope_global.
      CALL FUNCTION 'DEQUEUE_EZAI_SKILL'
        EXPORTING mandt = sy-mandt _scope = '1' _synchron = abap_true.
    ELSE.
      CALL FUNCTION 'DEQUEUE_EZAI_SKILL_PERS'
        EXPORTING mandt = sy-mandt owner = owner skill_id = key _scope = '1' _synchron = abap_true.
    ENDIF.
    IF audited = abap_true.
      audit( operation = operation scope = scope owner = owner skill_id = skill_id decision = result-status ).
    ENDIF.
  ENDMETHOD.

  METHOD change_locked.
    DATA row TYPE zai_skill.
    DATA(key) = skill_id.
    DATA(user) = owner.
    IF scope = gc_scope_global.
      SELECT SINGLE FOR UPDATE * FROM zai_skill CONNECTION (gc_connection)
        INTO row WHERE skill_id = key.
    ELSE.
      SELECT SINGLE FOR UPDATE * FROM zai_skill_person CONNECTION (gc_connection)
        INTO CORRESPONDING FIELDS OF row WHERE owner = user AND skill_id = key.
    ENDIF.
    IF sy-subrc <> 0 AND sy-subrc <> 4.
      result = VALUE #( status = 'ERROR' message = gc_error ). RETURN.
    ENDIF.
    DATA(exists) = CONV abap_bool( boolc( sy-subrc = 0 ) ).
    DATA(replacing) = CONV abap_bool( boolc( operation = 'REPLACE' OR operation = 'PUBLISH' ) ).
    IF exists = abap_true AND row-etag IS NOT INITIAL AND
        ( ( replacing = abap_true AND row-content = content )
          OR ( operation = 'ENABLE' AND row-enabled = enabled )
          OR ( operation = 'DEPLOY' AND row-deploy_mode = mode ) ).
      " 同一请求的重试返回当前结果，不再次更新内容、时间或 ETag。
      result = parse_row( row = row scope = scope owner = COND syuname( WHEN scope = gc_scope_personal THEN owner ) ).
      RETURN.
    ENDIF.
    IF ( exists = abap_true AND ( row-etag IS INITIAL OR row-etag <> expected_etag ) )
        OR ( exists = abap_false AND ( replacing = abap_false OR expected_etag IS NOT INITIAL ) ).
      result = VALUE #( status = 'CONFLICT' message = gc_changed ). RETURN.
    ENDIF.
    IF row-deploy_mode IS NOT INITIAL AND operation <> 'DEPLOY' AND confirm_deployed <> abap_true.
      result = VALUE #( status = 'DEPLOY_CONFIRM' message = '该技能已全员部署，请确认将影响当前客户端适用账号的会话。' ). RETURN.
    ENDIF.
    CASE operation.
      WHEN 'REPLACE' OR 'PUBLISH'.
        row-mandt = sy-mandt.
        row-skill_id = skill_id.
        row-name = entry-name.
        row-description = entry-description.
        row-content = content.
        IF operation = 'PUBLISH' AND exists = abap_false. row-enabled = abap_true. ENDIF.
      WHEN 'ENABLE'.
        IF enabled = abap_true.
          result = parse_row( row = row scope = scope owner = owner ).
          IF result-status <> 'OK'. RETURN. ENDIF.
        ELSE.
          CLEAR: row-deploy_mode, row-deployed_by.
        ENDIF.
        row-enabled = enabled.
      WHEN 'DEPLOY'.
        IF mode IS NOT INITIAL AND row-enabled <> abap_true.
          result = VALUE #( status = 'INVALID_SKILL' message = '启用全局技能后才能部署。' ). RETURN.
        ENDIF.
        row-deploy_mode = mode.
        row-deployed_by = COND syuname( WHEN mode IS NOT INITIAL THEN sy-uname ).
      WHEN 'DELETE'.
      WHEN OTHERS.
        result = VALUE #( status = 'INVALID_SKILL' message = '技能操作无效。' ). RETURN.
    ENDCASE.
    IF operation <> 'DELETE' AND row-deploy_mode IS NOT INITIAL.
      result = check_deployments( row ).
      IF result-status <> 'OK'. RETURN. ENDIF.
    ENDIF.
    IF operation <> 'DELETE'.
      row-etag = cl_system_uuid=>create_uuid_c32_static( ).
      row-updated_by = sy-uname.
      GET TIME STAMP FIELD row-updated_at.
    ENDIF.
    IF write_row( operation = operation scope = scope owner = owner row = row exists = exists ) = abap_false.
      result = VALUE #( status = 'CONFLICT' message = gc_changed ). RETURN.
    ENDIF.
    CLEAR result.
    result-status = 'OK'.
    IF replacing = abap_true. result-entry = entry. ENDIF.
    MOVE-CORRESPONDING row TO result-entry.
    result-entry-scope = scope.
    result-entry-owner = COND syuname( WHEN scope = gc_scope_personal THEN owner ).
  ENDMETHOD.

  METHOD write_row.
    IF scope = gc_scope_global.
      IF operation = 'DELETE'.
        DELETE zai_skill CONNECTION (gc_connection) FROM row.
      ELSEIF exists = abap_true.
        UPDATE zai_skill CONNECTION (gc_connection) FROM row.
      ELSE.
        INSERT zai_skill CONNECTION (gc_connection) FROM row.
      ENDIF.
    ELSE.
      DATA personal TYPE zai_skill_person.
      MOVE-CORRESPONDING row TO personal.
      personal-owner = owner.
      IF operation = 'DELETE'.
        DELETE zai_skill_person CONNECTION (gc_connection) FROM personal.
      ELSEIF exists = abap_true.
        UPDATE zai_skill_person CONNECTION (gc_connection) FROM personal.
      ELSE.
        INSERT zai_skill_person CONNECTION (gc_connection) FROM personal.
      ENDIF.
    ENDIF.
    success = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD check_deployments.
    DATA rows TYPE ty_rows.
    DATA always TYPE ty_deploy_rules.
    DATA matched TYPE ty_entries.
    DATA bytes TYPE i.
    DATA(key) = candidate-skill_id.
    SELECT * FROM zai_skill CONNECTION (gc_connection) INTO TABLE rows WHERE skill_id <> key
      AND enabled = abap_true AND ( deploy_mode = gc_deploy_always OR deploy_mode = gc_deploy_matched ).
    APPEND candidate TO rows.
    LOOP AT rows INTO DATA(row).
      DATA(parsed) = parse_row( row = row scope = gc_scope_global owner = space ).
      IF parsed-status <> 'OK'. result = parsed. RETURN. ENDIF.
      IF row-deploy_mode = gc_deploy_always.
        bytes = bytes + xstrlen( row-content ).
        IF bytes > gc_always_bytes.
          result = VALUE #( status = 'DEPLOYMENT_BUDGET' message = '每问必用技能合计超过 64 KiB，请先精简内容或撤回部分部署。' ). RETURN.
        ENDIF.
        merge_deployment( EXPORTING entry = parsed-entry IMPORTING compatible = DATA(ok) CHANGING rules = always ).
        IF ok = abap_false.
          result = VALUE #( status = 'DEPLOYMENT_CONFLICT' message = '每问必用技能的工具范围或首查工具互相冲突。' ). RETURN.
        ENDIF.
      ELSE.
        APPEND parsed-entry TO matched.
      ENDIF.
    ENDLOOP.
    LOOP AT matched INTO DATA(entry).
      DATA(combined) = always.
      merge_deployment( EXPORTING entry = entry IMPORTING compatible = ok CHANGING rules = combined ).
      IF ok = abap_false.
        result = VALUE #( status = 'DEPLOYMENT_CONFLICT'
          message = |场景技能 { entry-skill_id } 与每问必用技能的工具规则冲突。| ). RETURN.
      ENDIF.
    ENDLOOP.
    result-status = 'OK'.
  ENDMETHOD.

  METHOD merge_deployment.
    CLEAR compatible.
    IF entry-first_tool IS NOT INITIAL.
      IF rules-first_tool IS NOT INITIAL AND rules-first_tool <> entry-first_tool. RETURN. ENDIF.
      rules-first_tool = entry-first_tool.
    ENDIF.
    IF entry-allowed_tools IS NOT INITIAL.
      IF rules-tools IS INITIAL.
        rules-tools = entry-allowed_tools.
      ELSE.
        DATA shared TYPE string_table.
        LOOP AT rules-tools INTO DATA(tool).
          IF line_exists( entry-allowed_tools[ table_line = tool ] ). APPEND tool TO shared. ENDIF.
        ENDLOOP.
        IF shared IS INITIAL. RETURN. ENDIF.
        rules-tools = shared.
      ENDIF.
    ENDIF.
    IF rules-first_tool IS NOT INITIAL AND rules-tools IS NOT INITIAL
        AND NOT line_exists( rules-tools[ table_line = rules-first_tool ] ).
      RETURN.
    ENDIF.
    compatible = abap_true.
  ENDMETHOD.
ENDCLASS.
