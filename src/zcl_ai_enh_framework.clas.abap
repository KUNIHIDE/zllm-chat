CLASS zcl_ai_enh_framework DEFINITION PUBLIC FINAL CREATE PRIVATE
  GLOBAL FRIENDS zcl_ai_enhancement.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_boundary,
             status TYPE string, kind TYPE string, name TYPE string, position TYPE string,
             object_type TYPE string, object_name TYPE progname, line TYPE i,
           END OF ty_boundary,
           BEGIN OF ty_block,
             boundary TYPE ty_boundary,
             id TYPE i,
             host_program TYPE progname,
             full_name TYPE string,
             spot TYPE enhspotname,
             overwrite TYPE abap_bool,
             enhancement_mode TYPE enhmode,
             source_lines TYPE i,
             mapping_status TYPE string,
             mapping_reason TYPE string,
             content_kind TYPE string,
             physical_include TYPE progname,
             first_line TYPE i,
             last_line TYPE i,
           END OF ty_block,
           ty_blocks TYPE STANDARD TABLE OF ty_block WITH EMPTY KEY.
    " 纯内存比较：传入一份物理源码及候选增强块，不访问仓库，不决定读取权限。
    CLASS-METHODS compare_bodies IMPORTING source TYPE string_table hooks TYPE enh_hook_impl_it
                                 RETURNING VALUE(blocks) TYPE ty_blocks.
  PRIVATE SECTION.
    CLASS-METHODS describe_block IMPORTING hook TYPE enh_hook_impl RETURNING VALUE(block) TYPE ty_block.
    TYPES: BEGIN OF ty_header,
             id TYPE i,
             row_no TYPE i,
             ambiguous TYPE abap_bool,
           END OF ty_header,
           ty_headers TYPE HASHED TABLE OF ty_header WITH UNIQUE KEY id.
    CLASS-METHODS badi_definitions IMPORTING spot TYPE enhspotname EXPORTING defs TYPE enh_badi_data_it error TYPE string.
    CLASS-METHODS badi_detail IMPORTING enhancement TYPE enhname spot TYPE enhspotname definition TYPE enhbadiid
                                        implementation TYPE badi_impl_name
                              EXPORTING detail TYPE enh_badi_impl_data error TYPE string.
    CLASS-METHODS header_index IMPORTING source TYPE string_table RETURNING VALUE(result) TYPE ty_headers.
    CLASS-METHODS locate_body IMPORTING source TYPE string_table headers TYPE ty_headers hook TYPE enh_hook_impl
                              CHANGING block TYPE ty_block.
    CLASS-METHODS locate_boundaries CHANGING blocks TYPE ty_blocks.
    CLASS-METHODS read_blocks IMPORTING name TYPE enhname EXPORTING blocks TYPE ty_blocks error TYPE string.
ENDCLASS.

CLASS zcl_ai_enh_framework IMPLEMENTATION.
  METHOD badi_definitions.
    DATA tool TYPE REF TO cl_enh_tool_badi_def.
    CLEAR: defs, error.
    TRY.
        tool ?= cl_enh_factory=>get_enhancement_spot( spot_name = spot lock = space run_dark = 'X' ).
        defs = tool->get_badi_defs( im_version = 'A' ).
      CATCH cx_root.
        error = 'Unable to read the active BAdI enhancement spot.'.
    ENDTRY.
  ENDMETHOD.

  METHOD badi_detail.
    DATA tool TYPE REF TO cl_enh_tool_badi_impl.
    CLEAR: detail, error.
    TRY.
        tool ?= cl_enh_factory=>get_enhancement( enhancement_id = enhancement lock = space run_dark = 'X' ).
        IF tool->get_spot_name( version = 'A' ) = spot.
          DATA(rows) = tool->get_implementations( version = 'A' ).
          READ TABLE rows WITH KEY badi_name = definition impl_name = implementation INTO detail.
          IF sy-subrc = 0. RETURN. ENDIF.
        ENDIF.
        error = 'The active ENHO does not contain this BAdI implementation.'.
      CATCH cx_root.
        error = 'Unable to read the active BAdI implementation metadata.'.
    ENDTRY.
  ENDMETHOD.

  METHOD header_index.
    DATA: digits TYPE string, item TYPE ty_header.
    FIELD-SYMBOLS <old> TYPE ty_header.
    LOOP AT source INTO DATA(line).
      item-row_no = sy-tabix.
      FIND REGEX '^\s*ENHANCEMENT\s+([0-9]+)\s*\.\s*$' IN line IGNORING CASE SUBMATCHES digits.
      CHECK sy-subrc = 0.
      TRY.
          item-id = digits.
        CATCH cx_sy_conversion_overflow.
          CONTINUE.
      ENDTRY.
      INSERT item INTO TABLE result.
      IF sy-subrc <> 0.
        READ TABLE result WITH TABLE KEY id = item-id ASSIGNING <old>.
        <old>-ambiguous = abap_true.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD describe_block.
    block-id = hook-id.
    block-host_program = hook-programname.
    block-full_name = hook-full_name.
    block-spot = hook-spotname.
    block-overwrite = hook-overwrite.
    block-enhancement_mode = hook-enhmode.
    block-source_lines = lines( hook-source ).
    block-mapping_status = 'UNVERIFIED'.
  ENDMETHOD.

  METHOD compare_bodies.
    DATA(headers) = header_index( source ).
    LOOP AT hooks INTO DATA(hook).
      DATA(block) = describe_block( hook ).
      locate_body( EXPORTING source = source headers = headers hook = hook CHANGING block = block ).
      APPEND block TO blocks.
    ENDLOOP.
  ENDMETHOD.

  METHOD locate_body.
    DATA: row_no TYPE i, line TYPE string.
    READ TABLE headers WITH TABLE KEY id = hook-id INTO DATA(header).
    IF sy-subrc <> 0. block-mapping_reason = 'HEADER_MISSING'. RETURN. ENDIF.
    IF header-ambiguous = abap_true. block-mapping_reason = 'AMBIGUOUS_HEADER'. RETURN. ENDIF.
    row_no = header-row_no.
    DATA content TYPE string VALUE 'BLANK_ONLY'.
    LOOP AT hook-source INTO DATA(body_line).
      ADD 1 TO row_no.
      READ TABLE source INDEX row_no INTO line.
      IF sy-subrc <> 0 OR line <> body_line. block-mapping_reason = 'BODY_MISMATCH'. RETURN. ENDIF.
      " 生成边界不属于正文，即使两份输入同时含有它，也不能跨入相邻块。
      FIND REGEX '^\s*(ENDENHANCEMENT|ENHANCEMENT\s+[0-9]+)\s*\.\s*$' IN line IGNORING CASE.
      IF sy-subrc = 0. block-mapping_reason = 'NESTED_BOUNDARY'. RETURN. ENDIF.
      IF content <> 'SOURCE_TEXT'.
        FIND REGEX '^\s*$' IN line.
        IF sy-subrc <> 0.
          FIND REGEX '^(\*|\s*")' IN line.
          IF sy-subrc = 0. content = 'COMMENT_ONLY'. ELSE. content = 'SOURCE_TEXT'. ENDIF.
        ENDIF.
      ENDIF.
    ENDLOOP.
    ADD 1 TO row_no.
    READ TABLE source INDEX row_no INTO line.
    IF sy-subrc <> 0. block-mapping_reason = 'END_MARKER_MISSING'. RETURN. ENDIF.
    FIND REGEX '^\s*ENDENHANCEMENT\s*\.\s*$' IN line IGNORING CASE.
    IF sy-subrc <> 0. block-mapping_reason = 'END_MARKER_MISSING'. RETURN. ENDIF.
    block-content_kind = content.
    IF block-source_lines = 0.
      block-mapping_status = 'EMPTY'.
      block-content_kind = 'EMPTY'.
    ELSE.
      block-mapping_status = 'VERIFIED'.
      block-first_line = header-row_no + 1.
      block-last_line = row_no - 1.
    ENDIF.
  ENDMETHOD.

  METHOD locate_boundaries.
    TYPES: BEGIN OF ty_host, name TYPE progname, scanner TYPE REF TO cl_enh_scan_service, END OF ty_host.
    DATA: hosts TYPE HASHED TABLE OF ty_host WITH UNIQUE KEY name, unit TYPE progname, row TYPE i, subc TYPE trdir-subc,
          segments TYPE string_table, physical TYPE progname, source TYPE string_table.
    LOOP AT blocks ASSIGNING FIELD-SYMBOL(<block>).
      ASSIGN <block>-boundary TO FIELD-SYMBOL(<where>).
      <where>-status = 'UNKNOWN'.
      CHECK <block>-full_name IS NOT INITIAL AND <block>-host_program IS NOT INITIAL.
      IF cl_enh_scp_naming_utilities=>is_implicit_option( <block>-full_name ) = abap_false.
        <where>-status = 'NOT_IMPLICIT'. CONTINUE.
      ENDIF.
      " SAP 活动增强扫描器按完整路径返回宿主行，物理实现 Include 的行号属于另一套坐标。
      READ TABLE hosts WITH TABLE KEY name = <block>-host_program ASSIGNING FIELD-SYMBOL(<host>).
      IF sy-subrc <> 0.
        INSERT VALUE #( name = <block>-host_program ) INTO TABLE hosts ASSIGNING <host>.
        IF zcl_ai_repository=>may_read_program( <host>-name ) = abap_true.
          CREATE OBJECT <host>-scanner EXPORTING p_main_type = 'PROG' p_main_name = <host>-name p_main_program = <host>-name.
        ENDIF.
      ENDIF.
      CHECK <host>-scanner IS BOUND.
      CLEAR: unit, row.
      TRY.
          <host>-scanner->get_sourceinfo_for_option( EXPORTING p_version = 'A' p_fullname = <block>-full_name
                                                     IMPORTING p_include = unit p_line = row ).
        CATCH cx_enh_syntax_error. CLEAR <host>-scanner. CONTINUE.
      ENDTRY.
      CHECK unit IS NOT INITIAL AND row > 0.
      IF unit <> physical.
        physical = unit. CLEAR: source, subc.
        IF zcl_ai_repository=>may_read_program( unit ) = abap_true.
          SELECT SINGLE subc FROM trdir INTO subc WHERE name = unit.
          READ REPORT unit INTO source STATE 'A'.
          IF sy-subrc <> 0. CLEAR source. ENDIF.
        ENDIF.
      ENDIF.
      CHECK row <= lines( source ).
      <where>-status = 'VERIFIED'.
      <where>-object_type = 'PROG'. IF subc = 'I'. <where>-object_type = 'INCL'. ENDIF.
      <where>-object_name = unit. <where>-line = row.
      SPLIT <block>-full_name AT '\' INTO TABLE segments.
      IF segments[ lines( segments ) ] = 'EI'. DELETE segments INDEX lines( segments ). ENDIF.
      CHECK lines( segments ) >= 2.
      DATA(side) = segments[ lines( segments ) ].
      DATA(parent) = segments[ lines( segments ) - 1 ].
      IF side CP 'SE:*'. <where>-position = side+3. ENDIF.
      CHECK strlen( parent ) > 3.
      CASE parent(3).
        WHEN 'FO:'. <where>-kind = 'FORM'.
        WHEN 'FU:'. <where>-kind = 'FUNCTION'.
        WHEN 'ME:'. <where>-kind = 'METHOD'.
        WHEN 'IC:'. <where>-kind = 'INCLUDE'.
        WHEN 'PR:'. <where>-kind = 'PROGRAM'.
        WHEN OTHERS. <where>-kind = 'OTHER'. CONTINUE.
      ENDCASE.
      <where>-name = parent+3.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_blocks.
    TYPES: BEGIN OF ty_group, physical TYPE progname, hooks TYPE enh_hook_impl_it, END OF ty_group.
    DATA: groups TYPE SORTED TABLE OF ty_group WITH UNIQUE KEY physical, tool TYPE REF TO cl_enh_tool_hook_impl,
          source TYPE string_table, verified TYPE ty_blocks, reason TYPE string.
    TYPES: BEGIN OF ty_index, id TYPE i, host TYPE progname, impl TYPE progname, END OF ty_index.
    DATA mappings TYPE SORTED TABLE OF ty_index WITH NON-UNIQUE KEY id host.
    CLEAR: blocks, error.
    TRY.
        DATA(enh) = cl_enh_factory=>get_enhancement( enhancement_id = name lock = space run_dark = 'X' ).
        tool ?= enh.
        DATA(hooks) = tool->get_hook_impls( version = 'A' ).
      CATCH cx_sy_move_cast_error.
        error = 'ENHO is not a source-code enhancement implementation.'.
        RETURN.
      CATCH cx_root.
        error = 'Active enhancement metadata unavailable or access denied.'.
        RETURN.
    ENDTRY.
    IF hooks IS INITIAL.
      error = 'No active source enhancement blocks available.'.
      RETURN.
    ENDIF.
    " ED1 活动索引提供真实实现 Include；同一 Include 仅在切换时读取。
    SELECT DISTINCT id programname enhinclude FROM enhincinx INTO TABLE mappings
      WHERE enhname = name AND version = 'A' AND enhinclude <> space.
    LOOP AT hooks INTO DATA(hook).
      " 宿主与物理实现均按 READ_SOURCE 的所有者核权。路径可能还包含独立 Include。
      CHECK hook-programname IS NOT INITIAL AND zcl_ai_repository=>may_read_program( hook-programname ) = abap_true.
      DATA segments TYPE string_table.
      DATA hidden TYPE abap_bool.
      CLEAR hidden.
      SPLIT hook-full_name AT '\' INTO TABLE segments.
      LOOP AT segments INTO DATA(segment) WHERE table_line CP 'PR:*' OR table_line CP 'IC:*'.
        DATA(unit) = CONV progname( segment+3 ).
        IF unit IS INITIAL OR unit <> segment+3 OR zcl_ai_repository=>may_read_program( unit ) = abap_false.
          hidden = abap_true. EXIT.
        ENDIF.
      ENDLOOP.
      CHECK hidden = abap_false.
      READ TABLE mappings WITH TABLE KEY id = hook-id host = hook-programname INTO DATA(mapping).
      IF sy-subrc <> 0.
        DATA(block) = describe_block( hook ).
        block-mapping_reason = 'INDEX_MISSING'. APPEND block TO blocks. CONTINUE.
      ENDIF.
      DATA(next_idx) = sy-tabix + 1.
      READ TABLE mappings INDEX next_idx INTO DATA(following).
      IF sy-subrc = 0 AND following-id = mapping-id AND following-host = mapping-host.
        block = describe_block( hook ).
        block-mapping_reason = 'AMBIGUOUS_INDEX'. APPEND block TO blocks. CONTINUE.
      ENDIF.
      READ TABLE groups WITH TABLE KEY physical = mapping-impl ASSIGNING FIELD-SYMBOL(<group>).
      IF sy-subrc <> 0. INSERT VALUE #( physical = mapping-impl ) INTO TABLE groups ASSIGNING <group>. ENDIF.
      APPEND hook TO <group>-hooks.
    ENDLOOP.
    LOOP AT groups ASSIGNING <group>.
      CHECK zcl_ai_repository=>may_read_program( <group>-physical ) = abap_true.
      reason = 'SOURCE_UNAVAILABLE'.
      READ REPORT <group>-physical INTO source STATE 'A'.
      IF sy-subrc = 0. CLEAR reason. ENDIF.
      IF reason IS INITIAL.
        verified = compare_bodies( source = source hooks = <group>-hooks ).
        LOOP AT verified ASSIGNING FIELD-SYMBOL(<block>) WHERE mapping_status = 'VERIFIED'.
          <block>-physical_include = <group>-physical.
        ENDLOOP.
        APPEND LINES OF verified TO blocks.
      ELSE.
        LOOP AT <group>-hooks INTO hook.
          block = describe_block( hook ).
          block-mapping_reason = reason. APPEND block TO blocks.
        ENDLOOP.
      ENDIF.
    ENDLOOP.
    SORT blocks BY id host_program full_name.
    locate_boundaries( CHANGING blocks = blocks ).
  ENDMETHOD.
ENDCLASS.

