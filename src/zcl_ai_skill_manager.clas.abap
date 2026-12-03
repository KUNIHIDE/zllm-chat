CLASS zcl_ai_skill_manager DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CONSTANTS gc_max_bytes TYPE i VALUE 65536.
    TYPES: BEGIN OF ty_entry,
             skill_id TYPE string,
             name TYPE string,
             description TYPE string,
             enabled TYPE abap_bool,
             etag TYPE sysuuid_c32,
             updated_at TYPE timestampl,
             updated_by TYPE syuname,
           END OF ty_entry,
           ty_entries TYPE STANDARD TABLE OF ty_entry WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string,
             message TYPE string,
             entry TYPE ty_entry,
             entries TYPE ty_entries,
             markdown TYPE string,
             rules TYPE string,
           END OF ty_result.

    CLASS-METHODS can_manage RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS list IMPORTING admin TYPE abap_bool DEFAULT abap_false RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS load IMPORTING skill_id TYPE string admin TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS preview IMPORTING filename TYPE string content TYPE xstring RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS replace IMPORTING filename TYPE string content TYPE xstring expected_etag TYPE sysuuid_c32
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS set_enabled IMPORTING skill_id TYPE string enabled TYPE abap_bool expected_etag TYPE sysuuid_c32
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS delete IMPORTING skill_id TYPE string expected_etag TYPE sysuuid_c32 RETURNING VALUE(result) TYPE ty_result.

  PRIVATE SECTION.
    CONSTANTS gc_store TYPE tabname VALUE 'ZAI_SKILL'.
    CONSTANTS gc_admin_object TYPE xuobject VALUE 'S_TABU_NAM'.
    CONSTANTS gc_connection TYPE dbcon-con_name VALUE 'R/3*ZAISKILL'.
    CONSTANTS gc_bom TYPE x LENGTH 3 VALUE 'EFBBBF'.
    CONSTANTS gc_denied TYPE string VALUE '当前账号没有技能管理权限。'.
    CONSTANTS gc_missing TYPE string VALUE '当前客户端没有可读取的该技能。'.
    CONSTANTS gc_changed TYPE string VALUE '技能已在另一个窗口变更，请重新读取或预览后重试。'.
    CONSTANTS gc_error TYPE string VALUE '技能存储暂时不可用，请稍后重试。'.

    CLASS-METHODS valid_id IMPORTING skill_id TYPE string RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS validate_file IMPORTING filename TYPE string content TYPE xstring RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS parse_markdown IMPORTING markdown TYPE string CHANGING result TYPE ty_result.
    CLASS-METHODS change IMPORTING operation TYPE string skill_id TYPE string expected_etag TYPE sysuuid_c32
      entry TYPE ty_entry OPTIONAL content TYPE xstring OPTIONAL enabled TYPE abap_bool OPTIONAL
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS change_locked IMPORTING operation TYPE string skill_id TYPE zai_skill-skill_id
      expected_etag TYPE sysuuid_c32 entry TYPE ty_entry content TYPE xstring enabled TYPE abap_bool
      RETURNING VALUE(result) TYPE ty_result RAISING cx_uuid_error cx_sy_open_sql_db.
ENDCLASS.

CLASS zcl_ai_skill_manager IMPLEMENTATION.
  METHOD can_manage.
    " 被全局或当前事务关闭的检查不会作为管理权限通过。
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
        AUTHORITY-CHECK OBJECT 'S_TABU_NAM' ID 'TABLE' FIELD gc_store ID 'ACTVT' FIELD '02'.
        result = boolc( sy-subrc = 0 ).
      CATCH cx_root.
        CLEAR result.
    ENDTRY.
  ENDMETHOD.

  METHOD list.
    IF admin = abap_true AND can_manage( ) = abap_false.
      result = VALUE #( status = 'NO_AUTHORITY' message = gc_denied ). RETURN.
    ENDIF.
    TYPES: BEGIN OF ty_header,
             skill_id TYPE zai_skill-skill_id,
             name TYPE zai_skill-name,
             description TYPE zai_skill-description,
             enabled TYPE zai_skill-enabled,
             etag TYPE zai_skill-etag,
             updated_at TYPE zai_skill-updated_at,
             updated_by TYPE zai_skill-updated_by,
           END OF ty_header.
    DATA headers TYPE STANDARD TABLE OF ty_header WITH EMPTY KEY.
    TRY.
        IF admin = abap_true.
          SELECT skill_id name description enabled etag updated_at updated_by
            FROM zai_skill INTO TABLE headers ORDER BY skill_id.
        ELSE.
          SELECT skill_id name description enabled etag updated_at updated_by
            FROM zai_skill INTO TABLE headers WHERE enabled = abap_true ORDER BY skill_id.
        ENDIF.
        LOOP AT headers INTO DATA(header).
          APPEND INITIAL LINE TO result-entries ASSIGNING FIELD-SYMBOL(<entry>).
          MOVE-CORRESPONDING header TO <entry>.
        ENDLOOP.
        result-status = 'OK'.
      CATCH cx_root.
        result = VALUE #( status = 'ERROR' message = gc_error ).
    ENDTRY.
  ENDMETHOD.

  METHOD load.
    IF admin = abap_true AND can_manage( ) = abap_false.
      result = VALUE #( status = 'NO_AUTHORITY' message = gc_denied ). RETURN.
    ENDIF.
    IF valid_id( skill_id ) = abap_false.
      result = VALUE #( status = 'INVALID_SKILL' message = '技能 ID 格式无效。' ). RETURN.
    ENDIF.
    DATA key TYPE zai_skill-skill_id.
    DATA row TYPE zai_skill.
    key = skill_id.
    TRY.
        IF admin = abap_true.
          SELECT SINGLE * FROM zai_skill INTO row WHERE skill_id = key.
        ELSE.
          SELECT SINGLE * FROM zai_skill INTO row WHERE skill_id = key AND enabled = abap_true.
        ENDIF.
        IF sy-subrc <> 0.
          result = VALUE #( status = 'NOT_FOUND' message = gc_missing ). RETURN.
        ENDIF.
        result = validate_file( filename = 'SKILL.md' content = row-content ).
        IF result-status <> 'OK' OR result-entry-skill_id <> row-skill_id OR result-entry-name <> row-name
          OR result-entry-description <> row-description OR row-etag IS INITIAL.
          result = VALUE #( status = 'INVALID_SKILL' message = '技能存档无法校验，请联系管理员重新安装。' ). RETURN.
        ENDIF.
        MOVE-CORRESPONDING row TO result-entry.
      CATCH cx_root.
        result = VALUE #( status = 'ERROR' message = gc_error ).
    ENDTRY.
  ENDMETHOD.

  METHOD preview.
    IF can_manage( ) = abap_false.
      result = VALUE #( status = 'NO_AUTHORITY' message = gc_denied ). RETURN.
    ENDIF.
    result = validate_file( filename = filename content = content ).
    IF result-status <> 'OK'. RETURN. ENDIF.
    DATA key TYPE zai_skill-skill_id.
    key = result-entry-skill_id.
    TRY.
        SELECT SINGLE enabled etag updated_at updated_by FROM zai_skill
          INTO (result-entry-enabled, result-entry-etag, result-entry-updated_at, result-entry-updated_by)
          WHERE skill_id = key.
      CATCH cx_root.
        result = VALUE #( status = 'ERROR' message = gc_error ).
    ENDTRY.
  ENDMETHOD.

  METHOD replace.
    IF can_manage( ) = abap_false.
      result = VALUE #( status = 'NO_AUTHORITY' message = gc_denied ). RETURN.
    ENDIF.
    DATA(validated) = validate_file( filename = filename content = content ).
    IF validated-status <> 'OK'. result = validated. RETURN. ENDIF.
    result = change( operation = 'REPLACE' skill_id = validated-entry-skill_id expected_etag = expected_etag
      entry = validated-entry content = content ).
  ENDMETHOD.

  METHOD set_enabled.
    IF can_manage( ) = abap_false.
      result = VALUE #( status = 'NO_AUTHORITY' message = gc_denied ). RETURN.
    ENDIF.
    IF enabled <> abap_true AND enabled <> abap_false.
      result = VALUE #( status = 'INVALID_SKILL' message = '启用状态无效。' ). RETURN.
    ENDIF.
    result = change( operation = 'ENABLE' skill_id = skill_id expected_etag = expected_etag enabled = enabled ).
  ENDMETHOD.

  METHOD delete.
    IF can_manage( ) = abap_false.
      result = VALUE #( status = 'NO_AUTHORITY' message = gc_denied ). RETURN.
    ENDIF.
    result = change( operation = 'DELETE' skill_id = skill_id expected_etag = expected_etag ).
  ENDMETHOD.

  METHOD valid_id.
    IF strlen( skill_id ) > 32. RETURN. ENDIF.
    FIND REGEX '^[a-z0-9]+(-[a-z0-9]+)*$' IN skill_id MATCH OFFSET DATA(offset) MATCH LENGTH DATA(length).
    result = boolc( sy-subrc = 0 AND offset = 0 AND length = strlen( skill_id ) ).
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
    parse_markdown( EXPORTING markdown = markdown CHANGING result = result ).
  ENDMETHOD.

  METHOD parse_markdown.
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
          IF metadata-skill_id IS NOT INITIAL OR valid_id( value ) = abap_false.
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
    CALL FUNCTION 'ENQUEUE_EZAI_SKILL'
      EXPORTING mandt = sy-mandt skill_id = key _scope = '1'
      EXCEPTIONS foreign_lock = 1 system_failure = 2 OTHERS = 3.
    CASE sy-subrc.
      WHEN 1. result = VALUE #( status = 'CONFLICT' message = gc_changed ). RETURN.
      WHEN 2 OR 3. result = VALUE #( status = 'ERROR' message = gc_error ). RETURN.
    ENDCASE.
    TRY.
        result = change_locked( operation = operation skill_id = key expected_etag = expected_etag
          entry = entry content = content enabled = enabled ).
        " 只提交专用连接上的技能变更，锁在提交后由当前调用释放。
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
    CALL FUNCTION 'DEQUEUE_EZAI_SKILL'
      EXPORTING mandt = sy-mandt skill_id = key _scope = '1' _synchron = abap_true.
  ENDMETHOD.

  METHOD change_locked.
    DATA row TYPE zai_skill.
    DATA exists TYPE abap_bool.
    DATA(key) = skill_id.
    SELECT SINGLE FOR UPDATE * FROM zai_skill CONNECTION (gc_connection)
      INTO row WHERE skill_id = key.
    IF sy-subrc <> 0 AND sy-subrc <> 4.
      result = VALUE #( status = 'ERROR' message = gc_error ). RETURN.
    ENDIF.
    exists = boolc( sy-subrc = 0 ).
    IF ( exists = abap_true AND ( row-etag IS INITIAL OR row-etag <> expected_etag ) )
        OR ( exists = abap_false AND ( operation <> 'REPLACE' OR expected_etag IS NOT INITIAL ) ).
      result = VALUE #( status = 'CONFLICT' message = gc_changed ). RETURN.
    ENDIF.

    IF operation = 'DELETE'.
      DELETE zai_skill CONNECTION (gc_connection) FROM row.
    ELSEIF operation = 'ENABLE' AND row-enabled = enabled.
      result-status = 'OK'.
      MOVE-CORRESPONDING row TO result-entry.
      RETURN.
    ELSE.
      IF operation = 'REPLACE'.
        row-mandt = sy-mandt.
        row-skill_id = skill_id.
        row-name = entry-name.
        row-description = entry-description.
        row-content = content.
      ELSE.
        row-enabled = enabled.
      ENDIF.
      row-etag = cl_system_uuid=>create_uuid_c32_static( ).
      row-updated_by = sy-uname.
      GET TIME STAMP FIELD row-updated_at.
      IF exists = abap_true.
        UPDATE zai_skill CONNECTION (gc_connection) FROM row.
      ELSE.
        INSERT zai_skill CONNECTION (gc_connection) FROM row.
      ENDIF.
    ENDIF.
    IF sy-subrc = 0.
      result-status = 'OK'.
      MOVE-CORRESPONDING row TO result-entry.
    ELSE.
      result = VALUE #( status = 'CONFLICT' message = gc_changed ).
    ENDIF.
  ENDMETHOD.
ENDCLASS.
