CLASS zcl_ai_skill_manager DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CONSTANTS gc_max_bytes TYPE i VALUE 65536.
    TYPES: BEGIN OF ty_entry,
             skill_id TYPE string,
             name TYPE string,
             description TYPE string,
             allowed_tools TYPE string_table,
             first_tool TYPE string,
             enabled TYPE abap_bool,
             etag TYPE sysuuid_c32,
             updated_at TYPE timestampl,
             updated_by TYPE syuname,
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
             entries TYPE ty_entries,
             markdown TYPE string,
             rules TYPE string,
             license TYPE string,
             compatibility TYPE string,
             metadata TYPE ty_properties,
           END OF ty_result.

    CLASS-METHODS can_manage RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS list IMPORTING admin TYPE abap_bool DEFAULT abap_false RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS load IMPORTING skill_id TYPE string admin TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS inspect_file IMPORTING filename TYPE string content TYPE xstring RETURNING VALUE(result) TYPE ty_result.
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
    CLASS-METHODS validate_file IMPORTING filename TYPE string content TYPE xstring legacy TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS parse_markdown IMPORTING markdown TYPE string CHANGING result TYPE ty_result.
    CLASS-METHODS parse_legacy IMPORTING markdown TYPE string CHANGING result TYPE ty_result.
    CLASS-METHODS yaml_scalar IMPORTING raw TYPE string EXPORTING decoded TYPE string error TYPE string.
    CLASS-METHODS yaml_value IMPORTING header TYPE string_table indent TYPE i raw TYPE string
      EXPORTING decoded TYPE string error TYPE string CHANGING cursor TYPE i.
    CLASS-METHODS yaml_pair IMPORTING line TYPE string EXPORTING key TYPE string raw TYPE string error TYPE string.
    CLASS-METHODS apply_tools IMPORTING declaration TYPE string CHANGING result TYPE ty_result.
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
        result = validate_file( filename = 'SKILL.md' content = row-content legacy = abap_true ).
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
    result = inspect_file( filename = filename content = content ).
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
    DATA(validated) = inspect_file( filename = filename content = content ).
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
      parse_legacy( EXPORTING markdown = markdown CHANGING result = result ).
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
    IF first_tool IS NOT INITIAL AND ( NOT line_exists( known[ table_line = first_tool ] )
      OR ( tools IS NOT INITIAL AND NOT line_exists( tools[ table_line = first_tool ] ) ) ).
      result-message = 'zai-first-tool 须为一个已注册并在许可范围内的工具。'.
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
      IF operation = 'REPLACE'. result-entry = entry. ENDIF.
      MOVE-CORRESPONDING row TO result-entry.
    ELSE.
      result = VALUE #( status = 'CONFLICT' message = gc_changed ).
    ENDIF.
  ENDMETHOD.
ENDCLASS.
