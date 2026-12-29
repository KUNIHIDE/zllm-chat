CLASS zcl_ai_code_trace DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             object_type TYPE string, object_name TYPE string, package_name TYPE string,
             anchor_line TYPE i, anchor_column TYPE i, symbol TYPE string, offset TYPE i, max_results TYPE i,
           END OF ty_input,
           BEGIN OF ty_event,
             line TYPE i, col TYPE i, end_line TYPE i, end_col TYPE i, kind TYPE string,
             statement TYPE string, guards TYPE string, relation TYPE string,
             source_operand TYPE string, target_operand TYPE string, effect TYPE string,
             path_id TYPE i,
           END OF ty_event,
           BEGIN OF ty_path,
             joined_at TYPE string,
             id TYPE i, reachability TYPE string, required TYPE string_table, partial TYPE abap_bool,
           END OF ty_path,
           ty_paths TYPE STANDARD TABLE OF ty_path WITH EMPTY KEY,
           ty_events TYPE STANDARD TABLE OF ty_event WITH EMPTY KEY,
           BEGIN OF ty_bypass,
             opening TYPE i, departure TYPE i, skipped TYPE i, closing TYPE i,
             target TYPE string, closer TYPE string,
           END OF ty_bypass,
           ty_bypasses TYPE STANDARD TABLE OF ty_bypass WITH EMPTY KEY,
           " 语句编号只在当前源码指纹和过程内可用。0 代表进入过程前，不能推断为空。
           ty_ids TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line,
           BEGIN OF ty_origin,
             id TYPE i, line TYPE i, col TYPE i, path_id TYPE i, action TYPE string, statement TYPE string,
           END OF ty_origin,
           ty_origins TYPE SORTED TABLE OF ty_origin WITH UNIQUE KEY id,
           BEGIN OF ty_state,
             line TYPE i, col TYPE i, path_id TYPE i, action TYPE string, incoming TYPE ty_ids, outgoing TYPE ty_ids,
             copied_rc_from TYPE ty_ids, incomplete TYPE abap_bool, at_target TYPE abap_bool,
           END OF ty_state,
           ty_states TYPE STANDARD TABLE OF ty_state WITH EMPTY KEY,
           BEGIN OF ty_observation,
             line TYPE i, col TYPE i, producer TYPE i, rc_line TYPE i, role TYPE string, basis TYPE string,
           END OF ty_observation,
           BEGIN OF ty_binding,
             call_line TYPE i, call_col TYPE i, line TYPE i, col TYPE i, call_name TYPE string,
             direction TYPE string, formal TYPE string, actual TYPE string, transfer TYPE string,
             on_symbol TYPE abap_bool,
           END OF ty_binding,
           ty_bindings TYPE STANDARD TABLE OF ty_binding WITH EMPTY KEY,
           " 声明与具体调用分开。每个实参绑定都有自己的方向、传递方式和调用后观察。
           BEGIN OF ty_check,
             formal TYPE string, actual TYPE string, direction TYPE string, declared TYPE string,
             passing TYPE string, direction_check TYPE string, shape_check TYPE string,
             actual_shape TYPE string, expected_shape TYPE string, declaration_line TYPE i,
             normal_flow TYPE string, exception_flow TYPE string, repeated TYPE i,
             first_use TYPE string, use_line TYPE i, output_alias TYPE abap_bool,
           END OF ty_check,
           ty_checks TYPE STANDARD TABLE OF ty_check WITH EMPTY KEY,
           BEGIN OF ty_interface,
             call_line TYPE i, call_col TYPE i, target TYPE string, status TYPE string,
             basis TYPE string, exceptions TYPE abap_bool, subrc_line TYPE i, subrc_basis TYPE string, omitted TYPE i, checks TYPE ty_checks,
           END OF ty_interface,
           ty_interfaces TYPE STANDARD TABLE OF ty_interface WITH EMPTY KEY,
           BEGIN OF ty_condition,
             id TYPE string, statement TYPE string,
           END OF ty_condition,
           ty_conditions TYPE SORTED TABLE OF ty_condition WITH UNIQUE KEY id,
           BEGIN OF ty_stop,
             line TYPE i, col TYPE i, condition TYPE string, guards TYPE string, effect TYPE string,
           END OF ty_stop,
           ty_stops TYPE STANDARD TABLE OF ty_stop WITH EMPTY KEY,
           BEGIN OF ty_write,
             line TYPE i, col TYPE i, action TYPE string, statement TYPE string,
             required TYPE string_table, on_return TYPE string, reachability TYPE string,
           END OF ty_write,
           ty_writes TYPE STANDARD TABLE OF ty_write WITH EMPTY KEY,
           BEGIN OF ty_hop,
             " 非零仅表示调用点属于目标入值的可能来源，不能据此断言子过程执行或改值。
             entry_origin_id TYPE i,
             write_guards TYPE ty_conditions, source_sha256 TYPE string, writes TYPE ty_writes, writeback TYPE string,
             after_call TYPE ty_event, entry_may_survive TYPE abap_bool, formal_entry TYPE string,
             call_line TYPE i, call_col TYPE i, binding_line TYPE i, formal TYPE string, actual TYPE string,
             transfer TYPE string, status TYPE string, target_type TYPE string, target_name TYPE string,
             physical_include TYPE string, package_name TYPE string, first_line TYPE i, last_line TYPE i,
             first_reference TYPE ty_event, direct_mentions TYPE i, partial TYPE abap_bool,
           END OF ty_hop,
           ty_hops TYPE STANDARD TABLE OF ty_hop WITH EMPTY KEY,
           BEGIN OF ty_obstacle,
             line TYPE i, col TYPE i, path_id TYPE i, statement TYPE string, if_taken TYPE string, destination TYPE string,
           END OF ty_obstacle,
           ty_obstacles TYPE STANDARD TABLE OF ty_obstacle WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string, message TYPE string, physical_include TYPE string, package_name TYPE string,
             scope_type TYPE string, scope_name TYPE string, first_line TYPE i, last_line TYPE i,
             origins TYPE ty_origins, states TYPE ty_states, states_partial TYPE abap_bool,
             symbol TYPE string, basis TYPE string, issues TYPE string_table, events TYPE ty_events,
             truncated TYPE abap_bool, next_offset TYPE i, match_count TYPE i, earlier_events TYPE i,
             interfaces TYPE ty_interfaces, observations TYPE STANDARD TABLE OF ty_observation WITH EMPTY KEY,
             bypasses TYPE ty_bypasses, bindings TYPE ty_bindings, guard_sites TYPE ty_conditions,
             source_sha256 TYPE string, anchor_status TYPE string, target_event TYPE ty_event,
             prior_exits TYPE ty_obstacles, exits_partial TYPE abap_bool,
             paths TYPE ty_paths, hops TYPE ty_hops, block_stops TYPE ty_stops, facts_partial TYPE abap_bool,
           END OF ty_result.
    TYPES: BEGIN OF ty_site,
             physical_line TYPE i, col TYPE i, action TYPE string, operand TYPE string, sender TYPE string,
             activation TYPE string, prior_call_line TYPE i,
           END OF ty_site,
           ty_sites TYPE STANDARD TABLE OF ty_site WITH EMPTY KEY,
           BEGIN OF ty_index,
             basis TYPE string, sites TYPE ty_sites, truncated TYPE abap_bool,
           END OF ty_index.
    CLASS-METHODS local_sites IMPORTING page TYPE zcl_ai_repository=>ty_read_result targets TYPE string_table
      RETURNING VALUE(found) TYPE ty_sites.
    CLASS-METHODS local_site IMPORTING page TYPE zcl_ai_repository=>ty_read_result callee TYPE string
      RETURNING VALUE(row) TYPE i.
    CLASS-METHODS source_index IMPORTING page TYPE zcl_ai_repository=>ty_read_result RETURNING VALUE(result) TYPE ty_index.
    METHODS trace IMPORTING input TYPE ty_input flow TYPE abap_bool RETURNING VALUE(result) TYPE ty_result.
  PRIVATE SECTION.
    TYPES: BEGIN OF ty_block,
             kind TYPE string, name TYPE string, first TYPE i, last TYPE i,
           END OF ty_block,
           BEGIN OF ty_values,
             ids TYPE ty_ids, gap TYPE abap_bool,
           END OF ty_values,
           BEGIN OF ty_route,
             produced TYPE i, outcome TYPE i, rc_line TYPE i,
             vals TYPE ty_values, rc TYPE ty_values,
             joined_at TYPE string,
             live TYPE abap_bool, uncertain TYPE abap_bool,
             terms TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line,
           END OF ty_route,
           BEGIN OF ty_frame,
             fallthroughs TYPE i,
             positive TYPE abap_bool, single_pass TYPE abap_bool, endless TYPE abap_bool,
             entry TYPE ty_route, pending TYPE ty_route, joined TYPE ty_route,
             opener TYPE string, id TYPE string, branch TYPE string, loop TYPE abap_bool, first_step TYPE i,
           END OF ty_frame,
           BEGIN OF ty_step,
             route TYPE ty_route, event TYPE ty_event, words TYPE string_table,
             write_kind TYPE string, rc_kind TYPE string, out_values TYPE ty_values, copy_rc TYPE abap_bool,
             src TYPE string, dst TYPE string, uses_previous TYPE abap_bool, dynamic TYPE abap_bool, closed TYPE abap_bool,
             closing_index TYPE i, owner_step TYPE i, closing_row TYPE i, shared_row TYPE abap_bool,
             site_name TYPE string, token_from TYPE i,
           END OF ty_step,
           ty_steps TYPE STANDARD TABLE OF ty_step WITH EMPTY KEY,
           BEGIN OF ty_link,
             name TYPE string, first TYPE i, last TYPE i, guards TYPE string,
           END OF ty_link.
    DATA local_only TYPE abap_bool.
    TYPES: BEGIN OF ty_parameter,
             parameter TYPE fupararef-parameter, paramtype TYPE fupararef-paramtype, structure TYPE fupararef-structure,
             ref TYPE fupararef-reference, tab TYPE fupararef-table_of, lin TYPE fupararef-line_of,
           END OF ty_parameter,
           ty_parameters TYPE STANDARD TABLE OF ty_parameter WITH EMPTY KEY.
    METHODS function_parameters IMPORTING target TYPE string RETURNING VALUE(params) TYPE ty_parameters.
    METHODS check_interface IMPORTING pos TYPE i signature TYPE ty_parameters RETURNING VALUE(site) TYPE ty_interface.
    METHODS declared_shape IMPORTING name TYPE string RETURNING VALUE(shape) TYPE string.
    METHODS check_operand IMPORTING pos TYPE i param TYPE ty_parameter CHANGING item TYPE ty_check.
    METHODS observe_result IMPORTING pos TYPE i CHANGING item TYPE ty_check.
    METHODS check_calls IMPORTING selected TYPE ty_bindings.
    METHODS follow_calls.
    " 仅在目标语句的入值集合内认定为候选回写，坐标属于当前过程和同一源码版本。
    DATA entry_calls TYPE ty_ids.
    DATA target_call TYPE i.
    METHODS index_entry_calls IMPORTING before TYPE ty_route.
    METHODS entry_bindings.
    DATA conditions TYPE ty_conditions.
    METHODS binding_map IMPORTING step TYPE ty_step.
    METHODS record_context IMPORTING guards TYPE string.
    METHODS partial IMPORTING reason TYPE string.
    METHODS site IMPORTING w TYPE string_table RETURNING VALUE(item) TYPE ty_site.
    METHODS facts CHANGING step TYPE ty_step.
    DATA doc TYPE zcl_ai_call_hierarchy=>ty_unit.
    DATA options TYPE ty_input.
    DATA answer TYPE ty_result.
    DATA blocks TYPE STANDARD TABLE OF ty_block WITH EMPTY KEY.
    DATA frames TYPE STANDARD TABLE OF ty_frame WITH EMPTY KEY.
    DATA steps TYPE ty_steps.
    DATA skip TYPE zcl_ai_call_hierarchy=>ty_scopes.
    DATA block TYPE ty_block.
    DATA watched TYPE STANDARD TABLE OF ty_link WITH EMPTY KEY.
    METHODS issue IMPORTING reason TYPE string.
    METHODS load_form.
    DATA source_offset TYPE i.
    METHODS locate.
    " 过程内按语句序号做前向分析。正负编号分别表示整条判断成立和不成立。
    DATA current_path TYPE ty_route.
    METHODS merge IMPORTING incoming TYPE ty_route CHANGING aggregate TYPE ty_route.
    METHODS constrain IMPORTING term TYPE i CHANGING path TYPE ty_route.
    METHODS resolve_subrc IMPORTING term TYPE i CHANGING path TYPE ty_route.
    METHODS observe_input IMPORTING pos TYPE i mark TYPE ty_state.
    METHODS refine_calls.
    METHODS fork_arm IMPORTING word TYPE string pos TYPE i second TYPE string.
    METHODS enter_frame IMPORTING pos TYPE i.
    METHODS transfer IMPORTING pos TYPE i.
    METHODS close_frame IMPORTING closing TYPE string RETURNING VALUE(join_note) TYPE string.
    METHODS expose_path IMPORTING path TYPE ty_route RETURNING VALUE(id) TYPE i.
    METHODS original_guard IMPORTING st TYPE sstmnt RETURNING VALUE(text) TYPE string.
    METHODS focus.
    METHODS path_hint.
    METHODS collect.
    METHODS add_values IMPORTING incoming TYPE ty_values CHANGING bag TYPE ty_values.
    METHODS is_alias IMPORTING operand TYPE string RETURNING VALUE(found) TYPE abap_bool.
    METHODS apply_state IMPORTING pos TYPE i.
    METHODS expose_state IMPORTING pos TYPE i at_target TYPE abap_bool DEFAULT abap_false.
    METHODS expose_origin IMPORTING idx TYPE i.
    METHODS state_gap IMPORTING reason TYPE string.
    DATA aliases TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
    DATA return_values TYPE ty_values.
    TYPES: BEGIN OF ty_form_ref,
             pos TYPE i, ctx TYPE zcl_ai_call_hierarchy=>ty_context,
           END OF ty_form_ref.
    DATA forms TYPE SORTED TABLE OF ty_form_ref WITH UNIQUE KEY pos.
    METHODS link_forms.
    METHODS callee_writes IMPORTING direction TYPE string CHANGING hop TYPE ty_hop.
    METHODS next_observation IMPORTING pos TYPE i RETURNING VALUE(observation) TYPE ty_event.
    METHODS bypasses.
    CLASS-METHODS scan_page IMPORTING page TYPE zcl_ai_repository=>ty_read_result
      RETURNING VALUE(unit) TYPE zcl_ai_call_hierarchy=>ty_unit.
    METHODS static_target IMPORTING words TYPE string_table RETURNING VALUE(name) TYPE string.
    METHODS classify CHANGING step TYPE ty_step.
    METHODS text_write CHANGING step TYPE ty_step.
    METHODS compatible IMPORTING left TYPE string right TYPE string RETURNING VALUE(yes) TYPE abap_bool.
    METHODS follow IMPORTING backward TYPE abap_bool.
    METHODS filter IMPORTING flow TYPE abap_bool.
    METHODS refers IMPORTING token TYPE string symbol TYPE string RETURNING VALUE(yes) TYPE abap_bool.
    METHODS clean IMPORTING token TYPE string RETURNING VALUE(name) TYPE string.
    METHODS in_range IMPORTING token TYPE stokes RETURNING VALUE(yes) TYPE abap_bool.
    METHODS guard_text RETURNING VALUE(text) TYPE string.
    METHODS part IMPORTING words TYPE string_table pos TYPE i RETURNING VALUE(value) TYPE string.
    METHODS after IMPORTING words TYPE string_table marker TYPE string RETURNING VALUE(value) TYPE string.
ENDCLASS.

CLASS zcl_ai_code_trace IMPLEMENTATION.
  METHOD trace.
    CLEAR: source_offset, target_call, entry_calls, forms, aliases, return_values, conditions, doc, answer, blocks, frames, steps, skip, block, watched.
    options = input.
    options-object_type = to_upper( condense( input-object_type ) ).
    options-package_name = to_upper( condense( input-package_name ) ).
    IF options-max_results = 0. options-max_results = 24. ENDIF.
    answer-basis = 'STATIC_ACTIVE_PROCEDURE'.
    answer-status = 'INVALID_INPUT'.
    result = answer.
    IF options-anchor_line < 0 OR options-anchor_column < 0 OR ( options-anchor_line = 0 AND options-anchor_column > 0 )
      OR options-offset < 0 OR options-max_results NOT BETWEEN 1 AND 50 OR input-object_name IS INITIAL.
      result-message = 'Specify a source object, optional physical anchor, offset >= 0 and max_results 1..50.'. RETURN.
    ENDIF.
    IF flow = abap_true.
      answer-symbol = to_upper( condense( input-symbol ) ).
      FIND REGEX '^([A-Z_/][A-Z0-9_/]*|<[A-Z0-9_]+>)((->|=>|-)[A-Z0-9_/~]+)*(\[\])?$' IN answer-symbol.
      IF sy-subrc <> 0 OR strlen( answer-symbol ) > 120.
        result-message = 'Supply one exact ABAP identifier, field symbol or structure component.'. RETURN.
      ENDIF.
      options-symbol = answer-symbol. answer-symbol = clean( answer-symbol ).
    ELSEIF input-symbol IS NOT INITIAL.
      result-message = 'Use TRACE_DATA_FLOW for a symbol, or omit symbol for a path.'. RETURN.
    ENDIF.
    CASE options-object_type.
      WHEN 'PROG' OR 'INCL' OR 'FUNC' OR 'METH' OR 'FORM' OR 'UNIT_FUNC' OR 'UNIT_METH'.
      WHEN OTHERS. result-message = 'Supported objects: PROG, INCL, FUNC, METH, FORM (PHYSICAL=>FORM_NAME).'. RETURN.
    ENDCASE.
    IF options-object_type = 'UNIT_FUNC' OR options-object_type = 'UNIT_METH'.
      " 宿主要求单过程时不进入全单元扫描、编译上下文或跨过程调用路径。
      options-object_type = options-object_type+5.
      DATA(window) = zcl_ai_call_hierarchy=>procedure_window( kind = options-object_type
        name = to_upper( condense( input-object_name ) ) package_name = options-package_name ).
      IF window-first <= 0 OR ( options-anchor_line > 0 AND
        ( options-anchor_line < window-first OR options-anchor_line > window-last ) ).
        result-status = 'SCOPE_LIMIT'. result-message = 'No complete matching procedure or physical anchor outside this procedure.'. RETURN.
      ENDIF.
      source_offset = window-page-physical_start_line - 1.
      doc = window-doc.
      LOOP AT doc-statements ASSIGNING FIELD-SYMBOL(<statement>). ADD source_offset TO <statement>-trow. ENDLOOP.
      LOOP AT doc-tokens ASSIGNING FIELD-SYMBOL(<token>). ADD source_offset TO <token>-row. ENDLOOP.
      answer-physical_include = window-page-physical_include. answer-package_name = window-package_name.
      answer-source_sha256 = window-page-source_sha256.
      issue( 'PROCEDURE_ONLY_NO_CALL_EXPANSION' ).
    ELSEIF options-object_type = 'FORM'.
      load_form( ).
      IF answer-status <> 'OK'. result = answer. RETURN. ENDIF.
    ELSE.
      DATA(repo) = NEW zcl_ai_repository( ).
      DATA(found) = repo->get_object_info( VALUE #( object_type = options-object_type object_name = input-object_name
                                                   package_name = options-package_name ) ).
      IF found-status <> 'OK' OR lines( found-objects ) <> 1.
        result-status = found-status. result-message = found-message. RETURN.
      ENDIF.
      DATA(root) = found-objects[ 1 ].
      IF root-source_status <> 'READABLE'.
        result-status = 'SOURCE_UNAVAILABLE'. result-message = root-source_status. RETURN.
      ENDIF.
      DATA phys TYPE progname.
      phys = root-physical_include.
      IF phys IS INITIAL. phys = root-object_name. ENDIF.
      DATA(master) = phys.
      IF root-owner_type = 'CLAS'.
        master = cl_oo_classname_service=>get_classpool_name( CONV #( root-owner_name ) ).
      ELSEIF root-owner_type = 'PROG' AND root-owner_name IS NOT INITIAL.
        master = root-owner_name.
      ENDIF.
      DATA(kind) = CONV string( 'INCL' ).
      IF root-object_type = 'PROG'. kind = 'PROG'. ENDIF.
      DATA(scanner) = NEW zcl_ai_call_hierarchy( ).
      doc = scanner->scan_unit( physical = phys master = master kind = kind package_name = options-package_name lexical_only = abap_true ).
      " 本地类的实现可能在另一物理单元。目录归属不一定是编译宿主。
      IF kind = 'INCL' AND root-owner_type <> 'CLAS' AND
          line_exists( doc-issues[ reason = 'LOCAL_CLASS_DECLARATION_UNVERIFIED' ] ).
        DATA hosts TYPE STANDARD TABLE OF progname WITH EMPTY KEY.
        SELECT DISTINCT master INTO TABLE hosts UP TO 2 ROWS FROM d010inc WHERE include = phys ORDER BY master.
        IF lines( hosts ) = 1 AND hosts[ 1 ] <> master.
          DATA(owner) = repo->get_object_info( VALUE #( object_type = 'PROG' object_name = hosts[ 1 ]
                                                       package_name = options-package_name ) ).
          IF owner-status = 'OK' AND lines( owner-objects ) = 1 AND owner-objects[ 1 ]-source_status = 'READABLE'.
            DATA(retry) = scanner->scan_unit( physical = phys master = hosts[ 1 ] kind = kind
                                              package_name = options-package_name lexical_only = abap_true ).
            IF retry-source = doc-source AND retry-source IS NOT INITIAL.
              doc = retry.
            ELSE.
              answer-status = 'SOURCE_UNAVAILABLE'. issue( 'SOURCE_CONTEXT_CHANGED' ). result = answer. RETURN.
            ENDIF.
          ENDIF.
        ELSEIF lines( hosts ) > 1.
          issue( 'NO_UNIQUE_COMPILER_CONTEXT' ).
        ENDIF.
      ENDIF.
      LOOP AT doc-issues INTO DATA(problem). issue( problem-reason ). ENDLOOP.
      IF doc-source IS INITIAL.
        answer-status = 'SOURCE_UNAVAILABLE'. result = answer. RETURN.
      ENDIF.
      answer-physical_include = phys. answer-package_name = root-package_name.
      skip = doc-test_ranges. APPEND LINES OF doc-macro_ranges TO skip.
      TRY.
          cl_abap_message_digest=>calculate_hash_for_char(
            EXPORTING if_algorithm = 'SHA256' if_data = concat_lines_of( table = doc-source sep = cl_abap_char_utilities=>newline )
            IMPORTING ef_hashstring = DATA(digest) ).
          answer-source_sha256 = to_lower( digest ).
        CATCH cx_root. partial( 'SOURCE_DIGEST_UNAVAILABLE' ).
      ENDTRY.
    ENDIF.
    locate( ).
    IF answer-status = 'OK'. collect( ). ENDIF.
    IF answer-status = 'OK' AND local_only = abap_false. focus( ). ENDIF.
    IF answer-status = 'OK'.
      IF target_call > 0 AND steps[ target_call ]-words[ 1 ] <> 'PERFORM'.
        binding_map( steps[ target_call ] ).
      ENDIF.
      IF entry_calls IS NOT INITIAL. entry_bindings( ). ENDIF.
      filter( flow ).
    ENDIF.
    IF answer-status = 'OK'. bypasses( ). path_hint( ). ENDIF.
    " 限定单过程时保留本体的锚点、前置退出和入值分析，不解析调用目标。
    IF answer-status = 'OK' AND flow = abap_true AND local_only = abap_false AND options-object_type <> 'FORM' AND window-first = 0.
      link_forms( ). follow_calls( ).
    ENDIF.
    result = answer.
  ENDMETHOD.

  METHOD load_form.
    " 不经过整单元扫描、编译上下文探测或跨 Include 的 PERFORM 解析。
    DATA(key) = to_upper( condense( options-object_name ) ).
    answer-status = 'INVALID_INPUT'.
    answer-message = 'Use one physical program or Include and one exact routine: PHYSICAL=>FORM_NAME.'.
    SPLIT key AT '=>' INTO TABLE DATA(parts).
    CHECK lines( parts ) = 2.
    DATA(physical) = parts[ 1 ].
    DATA(routine) = parts[ 2 ].
    CHECK physical IS NOT INITIAL AND strlen( physical ) <= 40 AND physical CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
      AND routine IS NOT INITIAL AND strlen( routine ) <= 30 AND routine CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$%-'
      AND key = |{ physical }=>{ routine }|.

    " 只确认同一物理对象的实际类型、包和显示权限。对象类型留空会探测同名的其他类型。
    answer-status = 'NOT_FOUND'.
    answer-message = 'No visible active physical source in the requested scope.'.
    DATA subc TYPE trdir-subc.
    SELECT SINGLE subc FROM trdir INTO subc WHERE name = physical.
    CHECK sy-subrc = 0.
    DATA(repo) = NEW zcl_ai_repository( ).
    DATA(kind) = COND string( WHEN subc = 'I' THEN 'INCL' ELSE 'PROG' ).
    DATA(found) = repo->get_object_info( VALUE #( object_type = kind object_name = physical package_name = options-package_name ) ).
    CHECK found-status = 'OK' AND lines( found-objects ) = 1.
    DATA(info) = found-objects[ 1 ].
    CHECK info-source_status = 'READABLE' AND info-object_name = physical AND info-object_type = kind
      AND ( options-package_name IS INITIAL OR options-package_name = info-package_name ).

    " 同次读取取得完整例程和物理源码指纹。残页、边界不明或无权时均不补读其他来源。
    DATA(page) = repo->read_object( iv_object_type = 'FORM' iv_object_name = key iv_max_lines = zcl_ai_repository=>gc_hard_max_lines ).
    answer-status = 'SOURCE_UNAVAILABLE'. answer-message = page-message.
    CHECK page-success = abap_true.
    IF page-truncated = abap_true OR page-range_complete <> abap_true OR page-next_start_line > 0.
      answer-status = 'SCOPE_LIMIT'. answer-message = 'FORM exceeds one complete source page. Use READ_SOURCE with the same FORM key.'.
      RETURN.
    ENDIF.
    answer-message = 'Could not verify a single complete FORM in the authorized physical source.'.
    CHECK page-object_type = 'FORM' AND page-object_name = key AND page-physical_include = physical
      AND page-source_sha256 IS NOT INITIAL AND page-start_line > 0 AND page-start_line = page-physical_start_line
      AND page-end_line = page-physical_end_line AND page-returned_lines > 0
      AND page-end_line - page-start_line + 1 = page-returned_lines.
    IF options-anchor_line > 0 AND ( options-anchor_line < page-start_line OR options-anchor_line > page-end_line ).
      answer-status = 'NOT_FOUND'. answer-message = 'Physical anchor outside the named FORM.'. RETURN.
    ENDIF.

    " 只保留该例程的行表。扫描后立即还原物理坐标，所有分支、变量来源和实参位置共用同一行号。
    source_offset = page-start_line - 1.
    SPLIT page-source AT cl_abap_char_utilities=>newline INTO TABLE doc-source.
    CHECK lines( doc-source ) = page-returned_lines.
    LOOP AT doc-source ASSIGNING FIELD-SYMBOL(<row>).
      DATA(prefix) = |{ source_offset + sy-tabix } \||.
      DATA(len) = strlen( prefix ).
      IF strlen( <row> ) < len OR <row>(len) <> prefix. RETURN. ENDIF.
      <row> = <row>+len.
      IF <row> IS NOT INITIAL.
        IF <row>(1) <> ` `. RETURN. ENDIF.
        <row> = <row>+1.
      ENDIF.
    ENDLOOP.
    SCAN ABAP-SOURCE doc-source TOKENS INTO doc-tokens STATEMENTS INTO doc-statements WITHOUT TRMAC.
    CHECK sy-subrc = 0 AND lines( doc-statements ) >= 2.
    LOOP AT doc-statements ASSIGNING FIELD-SYMBOL(<st>).
      DATA(idx) = sy-tabix.
      IF <st>-from < 1 OR <st>-to < <st>-from OR <st>-to > lines( doc-tokens ). RETURN. ENDIF.
      DATA(head) = doc-tokens[ <st>-from ].
      IF idx = 1.
        IF head-row <> 1 OR head-str <> 'FORM' OR <st>-from = <st>-to OR <st>-terminator <> '.'
          OR doc-tokens[ <st>-from + 1 ]-str <> routine. RETURN. ENDIF.
      ELSEIF idx = lines( doc-statements ).
        IF head-str <> 'ENDFORM' OR <st>-from <> <st>-to OR <st>-terminator <> '.' OR <st>-trow <> page-returned_lines. RETURN. ENDIF.
      ELSE.
        CASE head-str.
          WHEN 'FORM' OR 'ENDFORM' OR 'DEFINE' OR 'END-OF-DEFINITION' OR 'TEST-SEAM' OR 'TEST-INJECTION' OR 'INCLUDE'.
            answer-message = 'Unsupported source boundary inside FORM. Use READ_SOURCE on this FORM only.'. RETURN.
        ENDCASE.
      ENDIF.
      ADD source_offset TO <st>-trow.
    ENDLOOP.
    LOOP AT doc-tokens ASSIGNING FIELD-SYMBOL(<token>).
      ADD source_offset TO <token>-row.
    ENDLOOP.
    answer-physical_include = physical. answer-package_name = info-package_name.
    answer-source_sha256 = page-source_sha256.
    answer-status = 'OK'. CLEAR answer-message.
    issue( 'FORM_ONLY_NO_CALL_EXPANSION' ).
  ENDMETHOD.

  METHOD issue.
    IF NOT line_exists( answer-issues[ table_line = reason ] ). APPEND reason TO answer-issues. ENDIF.
  ENDMETHOD.

  METHOD in_range.
    LOOP AT skip INTO DATA(span) WHERE first <= token-row AND last >= token-row.
      IF span-first = token-row AND token-col < span-col_from. CONTINUE. ENDIF.
      IF span-last = token-row AND token-col > span-col_to. CONTINUE. ENDIF.
      yes = abap_true. RETURN.
    ENDLOOP.
  ENDMETHOD.

  METHOD locate.
    " 坐标使用物理源文件。用语句下标划分过程，不能把同一行的多个过程连起来。
    DATA current TYPE ty_block.
    DATA event TYPE abap_bool.
    LOOP AT doc-statements INTO DATA(st).
      DATA(idx) = sy-tabix.
      CHECK st-from > 0 AND st-to >= st-from AND st-to <= lines( doc-tokens ).
      DATA(head) = doc-tokens[ st-from ].
      CHECK in_range( head ) = abap_false.
      DATA(word) = head-str.
      DATA second TYPE string. CLEAR second.
      IF st-to > st-from. second = doc-tokens[ st-from + 1 ]-str. ENDIF.
      IF second = '=' OR second = '?='. CONTINUE. ENDIF.
      event = abap_false.
      CASE word.
        WHEN 'START-OF-SELECTION' OR 'END-OF-SELECTION' OR 'INITIALIZATION' OR 'LOAD-OF-PROGRAM'
          OR 'TOP-OF-PAGE' OR 'END-OF-PAGE'.
          event = abap_true.
        WHEN 'AT'.
          IF second = 'SELECTION-SCREEN' OR second = 'LINE-SELECTION' OR second = 'USER-COMMAND' OR second = 'PF-STATUS'.
            event = abap_true.
          ENDIF.
      ENDCASE.
      IF word = 'FORM' OR word = 'FUNCTION' OR word = 'METHOD' OR word = 'MODULE' OR event = abap_true OR word = 'CLASS'.
        IF current-kind = 'EVENT'.
          current-last = idx - 1. APPEND current TO blocks. CLEAR current.
        ENDIF.
        CHECK word <> 'CLASS'.
        current = VALUE #( kind = word name = second first = idx ).
        IF event = abap_true. current-kind = 'EVENT'. current-name = |{ word } { second }|. ENDIF.
        LOOP AT doc-scopes INTO DATA(span) WHERE first = head-row AND col_from = head-col.
          current-name = span-name. current-kind = span-kind. EXIT.
        ENDLOOP.
      ELSEIF word = 'ENDFORM' OR word = 'ENDFUNCTION' OR word = 'ENDMETHOD' OR word = 'ENDMODULE'.
        IF current IS NOT INITIAL. current-last = idx. APPEND current TO blocks. CLEAR current. ENDIF.
      ENDIF.
    ENDLOOP.
    IF current-kind = 'EVENT'.
      current-last = lines( doc-statements ). APPEND current TO blocks.
    ENDIF.
    IF blocks IS INITIAL AND doc-statements IS NOT INITIAL AND skip IS INITIAL AND options-anchor_line > 0.
      APPEND VALUE #( kind = 'FRAGMENT' name = answer-physical_include first = 1 last = lines( doc-statements ) ) TO blocks.
      issue( 'FRAGMENT_ONLY_OUTER_SCOPE_UNKNOWN' ).
    ENDIF.
    LOOP AT blocks INTO DATA(candidate).
      DATA(start) = doc-statements[ candidate-first ].
      DATA(finish) = doc-statements[ candidate-last ].
      CHECK start-from > 0 AND finish-to >= start-from.
      DATA(first) = doc-tokens[ start-from ].
      " 精确具名过程已唯一解析时，错用文档行不应掩盖整个过程。
      IF options-object_type = 'FORM'.
        CHECK candidate-kind = 'FORM' AND candidate-first = 1 AND candidate-last = lines( doc-statements )
          AND |{ answer-physical_include }=>{ candidate-name }| = to_upper( condense( options-object_name ) ).
      ENDIF.
      IF options-object_type = 'FUNC'.
        CHECK ( candidate-kind = 'FUNC' OR candidate-kind = 'FUNCTION' ) AND candidate-name = to_upper( condense( options-object_name ) ).
      ENDIF.
      IF options-anchor_line > 0 AND lines( blocks ) = 1
        AND ( options-object_type = 'METH' OR options-object_type = 'FUNC' )
        AND to_upper( condense( options-object_name ) ) = candidate-name
        AND ( options-anchor_line < first-row OR options-anchor_line > finish-trow ).
        issue( 'ANCHOR_OUTSIDE_NAMED_SCOPE_USED_WHOLE_PROCEDURE' ).
        CLEAR: options-anchor_line, options-anchor_column.
      ENDIF.
      IF options-anchor_line > 0.
        CHECK first-row <= options-anchor_line AND finish-trow >= options-anchor_line.
        IF options-anchor_column > 0.
          IF first-row = options-anchor_line AND first-col >= options-anchor_column. CONTINUE. ENDIF.
          IF finish-trow = options-anchor_line AND finish-tcol + 1 < options-anchor_column. CONTINUE. ENDIF.
        ENDIF.
      ENDIF.
      IF block IS NOT INITIAL.
        answer-status = 'AMBIGUOUS'. answer-message = 'Choose one procedure by physical anchor_line and optional anchor_column.'. RETURN.
      ENDIF.
      block = candidate. answer-first_line = first-row. answer-last_line = finish-trow.
    ENDLOOP.
    IF block IS INITIAL.
      answer-status = 'NOT_FOUND'. answer-message = 'No supported procedure covers this location. Verify the physical object and line.'. RETURN.
    ENDIF.
    answer-scope_name = block-name. answer-scope_type = block-kind.
    answer-status = 'OK'.
  ENDMETHOD.

  METHOD guard_text.
    LOOP AT frames INTO DATA(frame).
      IF text IS NOT INITIAL. text = text && ' / '. ENDIF.
      text = text && frame-id.
      IF frame-branch IS NOT INITIAL. text = text && ' > ' && frame-branch. ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD part.
    IF pos > 0 AND pos <= lines( words ). value = words[ pos ]. ENDIF.
  ENDMETHOD.

  METHOD after.
    READ TABLE words WITH KEY table_line = marker TRANSPORTING NO FIELDS.
    CHECK sy-subrc = 0.
    DATA(pos) = sy-tabix + 1.
    WHILE pos <= lines( words ).
      value = words[ pos ].
      IF value <> 'TABLE' AND value <> 'CORRESPONDING' AND value <> 'FIELDS' AND value <> 'OF' AND value <> 'REFERENCE'.
        RETURN.
      ENDIF.
      CLEAR value. ADD 1 TO pos.
    ENDWHILE.
  ENDMETHOD.

  METHOD clean.
    name = token.
    CHECK token CA '@[('.
    REPLACE FIRST OCCURRENCE OF REGEX '^@' IN name WITH ''.
    REPLACE FIRST OCCURRENCE OF REGEX '\[\]$' IN name WITH ''.
    REPLACE FIRST OCCURRENCE OF REGEX '^(DATA|FIELD-SYMBOL)\(([^()]+)\)$' IN name WITH '$2'.
  ENDMETHOD.

  METHOD refers.
    DATA(name) = token.
    CHECK name IS NOT INITIAL AND symbol IS NOT INITIAL.
    IF name = symbol. yes = abap_true. RETURN. ENDIF.
    " 结构与其分量可以发生整体传递，相似名称不属于同一变量。
    DATA(size) = strlen( symbol ).
    IF strlen( name ) > size AND name(size) = symbol AND name+size(1) = '-'.
      yes = abap_true.
    ELSEIF strlen( name ) < size.
      size = strlen( name ).
      IF symbol(size) = name AND symbol+size(1) = '-'. yes = abap_true. ENDIF.
    ENDIF.
  ENDMETHOD.
  METHOD collect.
    " 扫描整个选中过程再分页。保留每个分支的位置，兄弟分支不能表示顺序必经。
    current_path = VALUE #( live = abap_true uncertain = boolc( block-kind = 'FRAGMENT' ) ).
    IF answer-symbol IS NOT INITIAL.
      INSERT 0 INTO TABLE current_path-vals-ids.
      INSERT 0 INTO TABLE current_path-rc-ids.
    ENDIF.
    DATA native TYPE abap_bool.
    DATA total TYPE i.
    DATA loop_flag TYPE abap_bool.
    DATA title TYPE string.
    DATA next_join TYPE string.
    " 只在存在 ENDSELECT 时补取语法结构，聚合查询不能夺走外层循环的结束点。
    DATA loop_selects TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line.
    LOOP AT doc-statements INTO DATA(q) FROM block-first TO block-last.
      CHECK q-from > 0 AND q-from <= lines( doc-tokens ) AND doc-tokens[ q-from ]-str = 'ENDSELECT'.
      DATA tokens TYPE zcl_ai_call_hierarchy=>ty_tokens.
      DATA statements TYPE zcl_ai_call_hierarchy=>ty_statements.
      DATA bounds TYPE STANDARD TABLE OF sstruc WITH EMPTY KEY.
      SCAN ABAP-SOURCE doc-source TOKENS INTO tokens STATEMENTS INTO statements STRUCTURES INTO bounds WITHOUT TRMAC.
      IF sy-subrc <> 0 OR lines( statements ) <> lines( doc-statements ).
        partial( 'UNBALANCED_CONTROL_CONTEXT' ). EXIT.
      ENDIF.
      LOOP AT bounds INTO DATA(bound) WHERE stmnt_from >= block-first AND stmnt_to <= block-last.
        CHECK bound-stmnt_from > 0 AND bound-stmnt_from < bound-stmnt_to.
        DATA(begin) = statements[ bound-stmnt_from ]-from.
        DATA(finish) = statements[ bound-stmnt_to ]-from.
        CHECK begin > 0 AND finish > 0 AND begin <= lines( tokens ) AND finish <= lines( tokens ) AND tokens[ begin ]-str = 'SELECT' AND tokens[ finish ]-str = 'ENDSELECT'.
        INSERT begin INTO TABLE loop_selects.
      ENDLOOP.
      EXIT.
    ENDLOOP.
    LOOP AT doc-statements INTO DATA(st) FROM block-first TO block-last.
      CHECK st-from > 0 AND st-to >= st-from AND st-to <= lines( doc-tokens ).
      DATA(head) = doc-tokens[ st-from ].
      IF in_range( head ) = abap_true. issue( 'MACRO_OR_TEST_SKIPPED' ). CONTINUE. ENDIF.
      IF head-str = 'EXEC' AND st-from < st-to AND doc-tokens[ st-from + 1 ]-str = 'SQL'.
        native = abap_true. issue( 'NATIVE_SQL_SKIPPED' ).
      ENDIF.
      IF head-str = 'ENDEXEC'. CLEAR native. CONTINUE. ENDIF.
      CHECK native IS INITIAL.
      total = total + st-to - st-from + 1.
      IF total > 60000 OR lines( steps ) >= 8000.
        answer-status = 'SCOPE_LIMIT'. answer-message = 'Procedure exceeds static analysis limit. Use READ_SOURCE in smaller ranges.'. RETURN.
      ENDIF.
      DATA(step) = VALUE ty_step( token_from = st-from event = VALUE #( line = head-row col = head-col + 1
        end_line = st-trow end_col = st-tcol + 1 ) ).
      " 旁证只有行号，遇到多个语句共用一行时不能唯一定位。原事件仍保留列号。
      IF ( st-from > 1 AND doc-tokens[ st-from - 1 ]-row = head-row )
        OR ( st-to < lines( doc-tokens ) AND doc-tokens[ st-to + 1 ]-row = st-trow ).
        step-shared_row = abap_true.
      ENDIF.
      LOOP AT doc-tokens INTO DATA(token) FROM st-from TO st-to.
        APPEND token-str TO step-words.
      ENDLOOP.
      DATA(word) = step-words[ 1 ].
      IF lines( step-words ) > 1 AND ( step-words[ 2 ] = '=' OR step-words[ 2 ] = '?=' ).
        CLEAR word.
      ENDIF.
      DATA(depth) = lines( frames ).
      IF depth > 64. answer-status = 'SCOPE_LIMIT'. answer-message = 'Nesting limit.'. RETURN. ENDIF.
      title = |{ word }@{ head-row }:{ head-col + 1 }|.
      IF word = 'ENDIF' OR word = 'ENDCASE' OR word = 'ENDLOOP' OR word = 'ENDDO' OR word = 'ENDWHILE'
        OR word = 'ENDTRY' OR word = 'ENDSELECT' OR word = 'ENDAT' OR word = 'ENDPROVIDE' OR word = 'ENDCATCH'.
        CLEAR next_join.
        IF depth > 0 AND word = |END{ frames[ depth ]-opener }|.
          " 从内往外闭合。退出只归属最近的一层循环，不用展示页的最后一行猜终点。
          IF frames[ depth ]-loop = abap_true.
            DATA(lo) = frames[ depth ]-first_step.
            LOOP AT steps ASSIGNING FIELD-SYMBOL(<exit>) FROM lo WHERE closed = abap_false.
              CASE <exit>-event-kind.
                WHEN 'EXIT_LOOP'.
                  <exit>-event-relation = |若执行则跳过本循环其余语句，从 { title } 之后继续|.
                  IF step-shared_row IS INITIAL.
                    <exit>-owner_step = lo - 1.
                    <exit>-closing_row = head-row.
                  ENDIF.
                WHEN 'CONTINUE'.
                  <exit>-event-relation = |结束本次迭代，循环边界 { title }|.
                WHEN 'CHECK_FALSE'.
                  <exit>-event-relation = |条件不成立时结束本次迭代，循环边界 { title }|.
                WHEN OTHERS. CONTINUE.
              ENDCASE.
              <exit>-closed = abap_true.
              <exit>-closing_index = lines( steps ) + 1.
            ENDLOOP.
          ENDIF.
          next_join = close_frame( title ).
          DELETE frames INDEX depth.
          " 旧式异常块在 ENDCATCH 处更新返回码。异常结果取决于执行，保留真实写点。
          IF word = 'ENDCATCH' AND answer-symbol IS NOT INITIAL AND current_path-live = abap_true.
            step-event-kind = 'EXCEPTION_STATUS'. step-event-statement = word.
            step-event-guards = guard_text( ). step-route = current_path.
            APPEND step TO steps.
            apply_state( lines( steps ) ).
          ENDIF.
        ELSE.
          issue( 'UNBALANCED_CONTROL_CONTEXT' ).
        ENDIF.
        CONTINUE.
      ENDIF.
      DATA(catch_system) = boolc( word = 'CATCH' AND part( words = step-words pos = 2 ) = 'SYSTEM-EXCEPTIONS' ).
      IF word = 'ELSEIF' OR word = 'ELSE' OR word = 'WHEN' OR ( word = 'CATCH' AND catch_system <> abap_true ) OR word = 'CLEANUP'.
        CLEAR next_join.
        IF depth > 0.
          fork_arm( word = word pos = lines( steps ) + 1 second = part( words = step-words pos = 2 ) ).
          frames[ depth ]-branch = title.
        ELSE.
          issue( 'UNBALANCED_CONTROL_CONTEXT' ).
        ENDIF.
      ENDIF.
      step-event-guards = guard_text( ).
      classify( CHANGING step = step ).
      IF step-event-kind IS NOT INITIAL.
        " 仅用词法摘要导航；不把省略空白、链式语句展开或长文本截断视为源码。
        LOOP AT step-words INTO DATA(piece).
          IF step-event-statement IS INITIAL. step-event-statement = piece.
          ELSE. step-event-statement = |{ step-event-statement } { piece }|. ENDIF.
          IF strlen( step-event-statement ) > 220.
            step-event-statement = step-event-statement(220) && '...'. partial( 'LONG_STATEMENT_READ_SOURCE' ). EXIT.
          ENDIF.
        ENDLOOP.
        facts( CHANGING step = step ).
        IF step-event-kind = 'BRANCH' OR step-event-kind = 'LOOP' OR word = 'SELECT' OR word = 'CHECK'.
          DATA(full) = original_guard( st ).
          IF full IS INITIAL OR line_exists( conditions[ id = title ] ).
            partial( 'GUARD_SOURCE_UNCERTAIN' ).
            DELETE TABLE conditions WITH TABLE KEY id = title.
            full = |{ word } ...|.
          ENDIF.
          INSERT VALUE #( id = title statement = full ) INTO TABLE conditions.
        ENDIF.
        step-route = current_path.
        " 合流标识只附在直接后继上，不随必要条件代入子分支或下一轮。
        step-route-joined_at = next_join.
        APPEND step TO steps.
        IF answer-symbol IS NOT INITIAL AND current_path-live = abap_true. apply_state( lines( steps ) ). ENDIF.
        transfer( lines( steps ) ).
        IF word = 'ELSEIF' OR ( word = 'WHEN' AND part( words = step-words pos = 2 ) <> 'OTHERS' ).
          constrain( EXPORTING term = lines( steps ) CHANGING path = current_path ).
          IF word = 'WHEN' AND depth > 0 AND frames[ depth ]-pending-produced > 0.
            resolve_subrc( EXPORTING term = 0 - lines( steps ) CHANGING path = frames[ depth ]-pending ).
          ENDIF.
        ENDIF.
      ENDIF.
      CLEAR next_join.
      CLEAR loop_flag.
      CASE word.
        WHEN 'LOOP' OR 'WHILE' OR 'DO' OR 'PROVIDE'. loop_flag = abap_true.
        WHEN 'SELECT'.
          " 扫描器以语句块闭合为准，避免把单条查询当作循环。
          CHECK line_exists( loop_selects[ table_line = st-from ] ).
          loop_flag = abap_true.
        WHEN 'AT'. CHECK lines( step-words ) >= 2. CHECK step-words[ 2 ] = 'FIRST' OR step-words[ 2 ] = 'LAST' OR step-words[ 2 ] = 'NEW' OR step-words[ 2 ] = 'END'.
        WHEN 'CATCH'. CHECK catch_system = abap_true.
        WHEN 'IF' OR 'CASE' OR 'TRY'.
        WHEN OTHERS. CONTINUE.
      ENDCASE.
      APPEND VALUE #( opener = word id = title loop = loop_flag first_step = lines( steps ) + 1 ) TO frames.
      enter_frame( lines( steps ) ).
    ENDLOOP.
    IF answer-symbol IS NOT INITIAL AND current_path-live = abap_true.
      add_values( EXPORTING incoming = current_path-vals CHANGING bag = return_values ).
    ENDIF.
    IF frames IS NOT INITIAL OR native = abap_true. issue( 'UNBALANCED_CONTROL_CONTEXT' ). ENDIF.
  ENDMETHOD.

  METHOD original_guard.
    " STOKES 可能截短长操作数，按物理行列取整条条件。链式语句不拼出虚假的判定式。
    CHECK st-terminator = '.' AND st-from > 0 AND st-from <= lines( doc-tokens ).
    DATA(head) = doc-tokens[ st-from ].
    CHECK head-row > source_offset AND st-trow >= head-row AND st-trow <= source_offset + lines( doc-source )
      AND st-trow - head-row < 40.
    DATA buf TYPE string.
    DO st-trow - head-row + 1 TIMES.
      DATA(row) = head-row + sy-index - 1.
      DATA(line) = CONV string( doc-source[ row - source_offset ] ).
      DATA(lo) = COND i( WHEN row = head-row THEN head-col ELSE 0 ).
      DATA(hi) = COND i( WHEN row = st-trow THEN st-tcol + 1 ELSE strlen( line ) ).
      IF lo < 0 OR hi < lo OR hi > strlen( line ) OR strlen( buf ) + hi - lo > 1000. RETURN. ENDIF.
      IF row <> head-row. buf = buf && cl_abap_char_utilities=>newline. ENDIF.
      buf = buf && substring( val = line off = lo len = hi - lo ).
    ENDDO.
    text = buf.
  ENDMETHOD.

  METHOD path_hint.
    " 仅解释锚点本身的静态条件。供模型在长回执中对照，全文仍按坐标逐项保留。
    CHECK answer-anchor_status = 'EXACT_EVENT' AND answer-target_event-path_id > 0.
    READ TABLE answer-paths INDEX answer-target_event-path_id INTO DATA(path).
    CHECK sy-subrc = 0.
    DATA(event) = answer-target_event.
    DATA(hint) = |目标 { event-line }:{ event-col } 的静态路径 { path-reachability }。|.
    IF path-partial = abap_true OR answer-exits_partial = abap_true.
      hint = hint && '存在未决或省略。'.
    ENDIF.
    IF path-joined_at IS NOT INITIAL. hint = hint && path-joined_at. ENDIF.
    IF event-kind = 'BRANCH'. hint = hint && '这里只表示到达判断，分支内语句另有条件。'. ENDIF.
    LOOP AT path-required INTO DATA(term).
      SPLIT term AT space INTO DATA(polarity) DATA(site).
      CASE polarity.
        WHEN 'TRUE'. DATA(verdict) = CONV string( '整体成立' ).
        WHEN 'FALSE'. verdict = '整体不成立'.
        WHEN 'MATCH'. verdict = '匹配'.
        WHEN 'NO_MATCH'. verdict = '未匹配'.
        WHEN 'IN_ITERATION'. verdict = '本轮内'.
        WHEN OTHERS. CONTINUE.
      ENDCASE.
      IF strlen( hint ) + strlen( site ) > 460.
        hint = hint && '其余见 paths。'. EXIT.
      ENDIF.
      hint = hint && |{ site } { verdict }。|.
    ENDLOOP.
    answer-message = hint && ' ' && answer-message.
  ENDMETHOD.

  METHOD index_entry_calls.
    CHECK before-live = abap_true.
    LOOP AT before-vals-ids INTO DATA(n).
      CHECK n > 0.
      READ TABLE steps INDEX n ASSIGNING FIELD-SYMBOL(<s>).
      CHECK sy-subrc = 0 AND <s>-event-kind = 'CALL' AND <s>-write_kind = 'POSSIBLE_WRITEBACK'.
      INSERT n INTO TABLE entry_calls.
    ENDLOOP.
  ENDMETHOD.

  METHOD entry_bindings.
    " 不改事件页、计数和续页位置。预留入值调用的实参，防止早期事件占满绑定窗口。
    LOOP AT entry_calls INTO DATA(idx).
      ASSIGN steps[ idx ] TO FIELD-SYMBOL(<s>).
      CHECK <s>-words[ 1 ] <> 'PERFORM'.
      binding_map( <s> ).
    ENDLOOP.
  ENDMETHOD.

  METHOD focus.
    " 目标一定要落在实际语句内。列未知且同一行有多句时不猜测。
    CHECK options-anchor_line > 0.
    answer-anchor_status = 'NO_EXACT_EVENT'.
    DATA target TYPE i.
    LOOP AT steps ASSIGNING FIELD-SYMBOL(<s>) WHERE event-line <= options-anchor_line AND event-end_line >= options-anchor_line.
      DATA(pos) = sy-tabix.
      IF options-anchor_column > 0.
        IF <s>-event-line = options-anchor_line AND <s>-event-col > options-anchor_column. CONTINUE. ENDIF.
        IF <s>-event-end_line = options-anchor_line AND <s>-event-end_col < options-anchor_column. CONTINUE. ENDIF.
      ENDIF.
      IF target > 0. answer-anchor_status = 'AMBIGUOUS_COLUMN'. RETURN. ENDIF.
      target = pos.
    ENDLOOP.
    CHECK target > 0.
    ASSIGN steps[ target ] TO FIELD-SYMBOL(<target>).
    answer-anchor_status = 'EXACT_EVENT'. answer-target_event = <target>-event.
    answer-target_event-path_id = expose_path( <target>-route ).
    record_context( <target>-event-guards ).
    IF answer-symbol IS NOT INITIAL.
      expose_state( pos = target at_target = abap_true ).
      index_entry_calls( <target>-route ).
      IF <target>-event-kind = 'CALL' OR <target>-event-kind = 'SPECIAL_CALL' OR <target>-event-kind = 'DEFERRED_CALL'.
        target_call = target.
      ENDIF.
    ENDIF.
    CHECK block-kind <> 'FRAGMENT' AND NOT line_exists( answer-issues[ table_line = 'UNBALANCED_CONTROL_CONTEXT' ] ).
    " 候选退出按同一轮内的先后及分支筛选。嵌套条件合在一起约束退出，不能分别取反。
    DATA(idx) = target.
    WHILE idx > 1.
      SUBTRACT 1 FROM idx.
      ASSIGN steps[ idx ] TO FIELD-SYMBOL(<prev>).
      CHECK <prev>-route-live = abap_true.
      ASSIGN <prev>-event TO FIELD-SYMBOL(<e>).
      CHECK <e>-kind = 'RETURN' OR <e>-kind = 'EXIT_BLOCK' OR <e>-kind = 'CHECK_FALSE' OR
            <e>-kind = 'EXIT_LOOP' OR <e>-kind = 'CONTINUE' OR <e>-effect = 'EXCEPTION_NO_NORMAL_FALLTHROUGH'.
      IF <prev>-closing_index > 0 AND target >= <prev>-closing_index. CONTINUE. ENDIF.
      CHECK compatible( left = <e>-guards right = <target>-event-guards ) = abap_true.
      IF lines( answer-prior_exits ) >= 10.
        answer-exits_partial = abap_true. partial( 'PRIOR_EXITS_LIMIT' ). EXIT.
      ENDIF.
      DATA(jump) = VALUE ty_obstacle( line = <e>-line col = <e>-col path_id = expose_path( <prev>-route )
        statement = <e>-statement if_taken = <e>-effect destination = <e>-relation ).
      INSERT jump INTO answer-prior_exits INDEX 1.
      record_context( <e>-guards ).
    ENDWHILE.
  ENDMETHOD.

METHOD resolve_subrc.
    " 唯一直接前驱且判断不含其他条件才拆分。跨调用、跨轮、复杂布尔式不猜测。
    DATA(origin) = path-produced.
    DATA(test) = abs( term ).
    CHECK origin > 0 AND path-live = abap_true AND path-uncertain IS INITIAL
      AND NOT line_exists( answer-issues[ table_line = 'MACRO_OR_TEST_SKIPPED' ] )
      AND lines( path-rc-ids ) = 1 AND path-rc-gap IS INITIAL AND path-rc-ids[ 1 ] = origin
      AND test <= lines( steps ) AND test > origin.
    DATA(w) = steps[ test ]-words.
    DATA(branch) = CONV i( 0 ).
    IF test = origin + 1 AND ( w[ 1 ] = 'IF' OR w[ 1 ] = 'CHECK' ) AND ( lines( w ) = 4 OR lines( w ) = 5 )
      AND ( w[ 2 ] = 'SY-SUBRC' OR w[ 2 ] = 'SYST-SUBRC' ).
      IF lines( w ) = 5.
        CHECK w[ 3 ] = 'IS' AND w[ 4 ] = 'NOT' AND w[ 5 ] = 'INITIAL'.
        branch = -1.
      ELSEIF w[ 4 ] = '0' OR ( w[ 3 ] = 'IS' AND w[ 4 ] = 'INITIAL' ).
        IF w[ 3 ] = '=' OR w[ 3 ] = 'EQ' OR w[ 3 ] = 'IS'. branch = 1.
        ELSEIF w[ 3 ] = '<>' OR w[ 3 ] = 'NE'. branch = -1. ENDIF.
      ELSEIF ( w[ 4 ] = '4' OR w[ 4 ] = '8' ) AND ( w[ 3 ] = '=' OR w[ 3 ] = 'EQ' ) AND term > 0.
        branch = -1.
      ENDIF.
    ELSEIF test = origin + 2 AND lines( w ) = 2 AND w[ 1 ] = 'WHEN' AND w[ 2 ] = '0'.
      DATA(selector) = steps[ test - 1 ]-words.
      CHECK lines( selector ) = 2 AND selector[ 1 ] = 'CASE'
        AND ( selector[ 2 ] = 'SY-SUBRC' OR selector[ 2 ] = 'SYST-SUBRC' ).
      branch = 1.
    ENDIF.
    CHECK branch <> 0.
    IF term < 0. branch = 0 - branch. ENDIF.
    ASSIGN steps[ origin ] TO FIELD-SYMBOL(<from>).
    IF <from>-event-kind = 'READ_TABLE'.
      " COMPARING 的 2 也可能已传入，TRANSPORTING 的命中只更新选中字段。
      IF branch < 0.
        CHECK NOT line_exists( <from>-words[ table_line = 'COMPARING' ] ).
        path-vals = <from>-route-vals.
      ELSEIF <from>-event-effect = 'READ_ROW_ON_HIT'.
        path-vals = VALUE #( ids = VALUE #( ( origin ) ) ).
      ENDIF.
    ELSEIF branch > 0.
      " 异常可以映射为零。仅全是明确非零数字的映射才据此认定正常返回边。
      DATA(idx) = line_index( <from>-words[ table_line = 'EXCEPTIONS' ] ).
      CHECK idx > 0 AND idx < lines( <from>-words ).
      WHILE idx < lines( <from>-words ).
        IF idx + 3 > lines( <from>-words ) OR <from>-words[ idx + 2 ] <> '='. RETURN. ENDIF.
        DATA(number) = <from>-words[ idx + 3 ].
        IF number CN '0123456789' OR number NA '123456789'. RETURN. ENDIF.
        ADD 3 TO idx.
      ENDWHILE.
    ENDIF.
    path-outcome = branch. path-rc_line = steps[ test ]-event-line.
  ENDMETHOD.

  METHOD observe_input.
    " 仅记直接读操作。清空、重写、同名形参及派生变量的出现都不能证明消费本次结果。
    ASSIGN steps[ pos ] TO FIELD-SYMBOL(<s>).
    DATA(origin) = <s>-route-produced.
    CHECK origin > 0 AND <s>-route-live = abap_true AND <s>-route-uncertain IS INITIAL
      AND answer-paths[ mark-path_id ]-reachability = 'STATIC_POSSIBLE' AND answer-paths[ mark-path_id ]-partial IS INITIAL.
    DATA(row) = VALUE ty_observation( line = mark-line col = mark-col producer = origin rc_line = <s>-route-rc_line ).
    IF ( <s>-event-kind = 'ASSIGNMENT' OR <s>-event-kind = 'MOVE' )
      AND refers( token = <s>-src symbol = answer-symbol ) = abap_true.
      row-role = 'OPERAND'.
    ELSEIF <s>-event-kind = 'LOOP' AND <s>-words[ 1 ] = 'LOOP'.
      IF refers( token = <s>-src symbol = answer-symbol ) = abap_true. row-role = 'ITERATION'. ENDIF.
    ELSEIF <s>-event-kind = 'BRANCH' OR <s>-event-kind = 'CHECK_FALSE' OR <s>-words[ 1 ] = 'WHILE'.
      CHECK <s>-words[ 1 ] <> 'WHEN' AND <s>-words[ 1 ] <> 'CATCH'.
      LOOP AT <s>-words INTO DATA(word) FROM 2.
        " 条件中嵌套方法的同名形参不代表读取当前变量。
        IF word CP '*(' AND word <> '('. RETURN. ENDIF.
        IF refers( token = word symbol = answer-symbol ) = abap_true. row-role = 'CONDITION'. ENDIF.
      ENDLOOP.
    ENDIF.
    CHECK row-role IS NOT INITIAL.
    ASSIGN steps[ origin ] TO FIELD-SYMBOL(<from>).
    IF <from>-event-kind = 'READ_TABLE'.
      row-basis = COND #( WHEN <s>-route-outcome < 0 THEN 'READ_MISS_PRIOR'
                          WHEN <s>-route-outcome = 0 THEN 'READ_HIT_OR_PRIOR'
                          WHEN <from>-event-effect = 'READ_FIELDS_ON_HIT' THEN 'READ_PARTIAL'
                          ELSE 'READ_HIT' ).
    ELSE.
      row-basis = COND #( WHEN <s>-route-outcome < 0 THEN 'EXCEPTION_UNVERIFIED'
                          WHEN <s>-route-outcome > 0 THEN 'NORMAL_UNVERIFIED'
                          ELSE 'CALL_UNVERIFIED' ).
    ENDIF.
    expose_origin( origin ).
    APPEND row TO answer-observations.
  ENDMETHOD.

  METHOD refine_calls.
    " 只消费已授权、已核对的活动形参。条件是正常继续或异常映射，并非运行时发生证明。
    LOOP AT answer-observations ASSIGNING FIELD-SYMBOL(<r>) WHERE basis = 'EXCEPTION_UNVERIFIED' OR basis = 'NORMAL_UNVERIFIED'.
      DATA(pos) = <r>-producer.
      ASSIGN steps[ pos ] TO FIELD-SYMBOL(<call>).
      READ TABLE answer-interfaces WITH KEY call_line = <call>-event-line call_col = <call>-event-col ASSIGNING FIELD-SYMBOL(<site>).
      CHECK sy-subrc = 0.
      IF <site>-status = 'CONFLICT'. <r>-basis = 'CALL_CONFLICT'. CONTINUE. ENDIF.
      CHECK <site>-status = 'DIRECTIONS_CHECKED'.
      DATA(count) = 0.
      DATA(arg) = VALUE ty_check( ).
      LOOP AT <site>-checks INTO DATA(c) WHERE direction <> 'EXPORTING'.
        CHECK refers( token = clean( c-actual ) symbol = answer-symbol ) = abap_true.
        ADD 1 TO count. arg = c.
      ENDLOOP.
      CHECK count = 1 AND arg-output_alias IS INITIAL AND arg-actual = answer-symbol.
      DATA(failed) = CONV abap_bool( boolc( <r>-basis = 'EXCEPTION_UNVERIFIED' ) ).
      IF arg-passing = 'REFERENCE'.
        <r>-basis = COND #( WHEN failed = abap_true THEN 'EXCEPTION_REFERENCE_MAY_CHANGE' ELSE 'NORMAL_REFERENCE_MAY_CHANGE' ).
        CONTINUE.
      ENDIF.
      CHECK arg-passing = 'VALUE'.
      IF failed = abap_true.
        <r>-basis = 'EXCEPTION_NO_COPY_PRIOR'.
      ELSEIF arg-declared = 'E'.
        <r>-basis = 'NORMAL_OUTPUT_OR_INITIAL'.
      ELSE.
        <r>-basis = 'NORMAL_INOUT_COPY_BACK'. CONTINUE.
      ENDIF.
      READ TABLE answer-states WITH KEY line = <r>-line col = <r>-col ASSIGNING FIELD-SYMBOL(<mark>).
      CHECK sy-subrc = 0.
      IF failed = abap_true.
        <mark>-incoming = <call>-route-vals-ids.
        IF <mark>-at_target = abap_true. DELETE TABLE entry_calls WITH TABLE KEY table_line = pos. ENDIF.
      ELSE.
        <mark>-incoming = VALUE #( ( pos ) ).
      ENDIF.
      IF <mark>-action = 'OBSERVE'. <mark>-outgoing = <mark>-incoming. ENDIF.
      LOOP AT <mark>-incoming INTO DATA(id). expose_origin( id ). ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD constrain.
    CHECK path-live = abap_true.
    IF lines( path-terms ) >= 64.
      path-uncertain = abap_true. partial( 'PATH_TERMS_LIMIT' ). RETURN.
    ENDIF.
    INSERT term INTO TABLE path-terms.
    IF path-produced > 0. resolve_subrc( EXPORTING term = term CHANGING path = path ). ENDIF.
  ENDMETHOD.

  METHOD merge.
    " 只有全部可达前驱都要求的条件才保留。退回或退出的一臂不参与后续合流。
    CHECK incoming-live = abap_true.
    IF aggregate-live IS INITIAL. aggregate = incoming. RETURN. ENDIF.
    IF answer-symbol IS NOT INITIAL.
      add_values( EXPORTING incoming = incoming-vals CHANGING bag = aggregate-vals ).
      add_values( EXPORTING incoming = incoming-rc CHANGING bag = aggregate-rc ).
    ENDIF.
    IF aggregate-produced <> incoming-produced.
      CLEAR: aggregate-produced, aggregate-outcome, aggregate-rc_line.
    ELSEIF aggregate-outcome <> incoming-outcome OR aggregate-rc_line <> incoming-rc_line.
      CLEAR: aggregate-outcome, aggregate-rc_line.
    ENDIF.
    IF incoming-uncertain = abap_true. aggregate-uncertain = abap_true. ENDIF.
    LOOP AT aggregate-terms INTO DATA(term).
      IF NOT line_exists( incoming-terms[ table_line = term ] ). DELETE aggregate-terms. ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD enter_frame.
    ASSIGN frames[ lines( frames ) ] TO FIELD-SYMBOL(<f>).
    <f>-entry = current_path.
    <f>-pending = current_path.
    IF <f>-loop = abap_true.
      ASSIGN steps[ pos ] TO FIELD-SYMBOL(<loop>).
      IF <f>-opener = 'DO'.
        IF lines( <loop>-words ) = 1.
          <f>-endless = abap_true.
        ELSEIF lines( <loop>-words ) = 3 AND <loop>-words[ 3 ] = 'TIMES'.
          IF <loop>-words[ 2 ] CO '0123456789' AND <loop>-words[ 2 ] CA '123456789'.
            <f>-positive = abap_true.
          ENDIF.
          IF <loop>-words[ 2 ] = '1'. <f>-single_pass = abap_true. ENDIF.
          IF <loop>-words[ 2 ] = '0'. CLEAR current_path. ENDIF.
        ENDIF.
      ENDIF.
      IF answer-symbol IS NOT INITIAL AND <f>-single_pass IS INITIAL AND current_path-live = abap_true.
        current_path-vals-gap = abap_true. current_path-rc-gap = abap_true.
        CLEAR: current_path-produced, current_path-outcome, current_path-rc_line.
      ENDIF.
      constrain( EXPORTING term = pos CHANGING path = current_path ).
      RETURN.
    ENDIF.
    CASE <f>-opener.
      WHEN 'IF'.
        constrain( EXPORTING term = pos CHANGING path = current_path ).
        constrain( EXPORTING term = 0 - pos CHANGING path = <f>-pending ).
      WHEN 'CASE'. CLEAR current_path.
      WHEN 'TRY' OR 'CATCH'. partial( 'EXCEPTION_DISPATCH_UNKNOWN' ).
      WHEN 'AT'. current_path-uncertain = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD fork_arm.
    " 分支语句本身的条件此时尚未求值。仅前面未命中的条件适用于该语句。
    ASSIGN frames[ lines( frames ) ] TO FIELD-SYMBOL(<f>).
    IF current_path-live = abap_true. ADD 1 TO <f>-fallthroughs. ENDIF.
    merge( EXPORTING incoming = current_path CHANGING aggregate = <f>-joined ).
    current_path = <f>-pending.
    CASE word.
      WHEN 'ELSE'. CLEAR <f>-pending.
      WHEN 'ELSEIF' OR 'WHEN'.
        IF word = 'WHEN' AND second = 'OTHERS'.
          CLEAR <f>-pending.
        ELSE.
          constrain( EXPORTING term = 0 - pos CHANGING path = <f>-pending ).
        ENDIF.
      WHEN OTHERS.
        current_path = <f>-entry. current_path-uncertain = abap_true.
    ENDCASE.
  ENDMETHOD.

  METHOD transfer.
    " 只对可确认的结构跳转建边。异常分派、屏幕流及消息的处理取决于调用环境。
    ASSIGN steps[ pos ] TO FIELD-SYMBOL(<step>).
    DATA(kind) = <step>-event-kind.
    IF <step>-words[ 1 ] = 'SUBMIT' AND kind <> 'ASSIGNMENT'.
      DATA(ret) = line_index( <step>-words[ table_line = 'RETURN' ] ).
      IF kind <> 'CALL' OR ret < 2 OR <step>-words[ ret - 1 ] <> 'AND'.
        current_path-uncertain = abap_true. partial( 'SUBMIT_RETURN_UNVERIFIED' ).
      ENDIF.
    ENDIF.
    IF answer-symbol IS NOT INITIAL AND current_path-live = abap_true AND
      ( kind = 'RETURN' OR kind = 'EXIT_BLOCK' OR <step>-event-effect = 'LEAVE_PROCEDURE_IF_FALSE' ).
      add_values( EXPORTING incoming = current_path-vals CHANGING bag = return_values ).
    ENDIF.
    CASE kind.
      WHEN 'RETURN' OR 'EXIT_BLOCK'. CLEAR current_path.
      WHEN 'CHECK_FALSE' OR 'EXIT_LOOP' OR 'CONTINUE'.
        DATA(edge) = current_path.
        IF kind = 'CHECK_FALSE'.
          constrain( EXPORTING term = 0 - pos CHANGING path = edge ).
          constrain( EXPORTING term = pos CHANGING path = current_path ).
        ELSE. CLEAR current_path. ENDIF.
        DATA(level) = lines( frames ).
        WHILE level > 0.
          ASSIGN frames[ level ] TO FIELD-SYMBOL(<f>).
          IF <f>-loop = abap_true.
            IF answer-symbol IS NOT INITIAL AND edge-live = abap_true AND <f>-single_pass IS INITIAL.
              add_values( EXPORTING incoming = edge-vals CHANGING bag = <f>-entry-vals ).
              add_values( EXPORTING incoming = edge-rc CHANGING bag = <f>-entry-rc ).
            ENDIF.
            IF kind = 'EXIT_LOOP' OR <f>-positive = abap_true.
              merge( EXPORTING incoming = edge CHANGING aggregate = <f>-joined ).
            ENDIF.
            EXIT.
          ENDIF.
          SUBTRACT 1 FROM level.
        ENDWHILE.
      WHEN 'RAISE'.
        IF part( words = <step>-words pos = 2 ) = 'EVENT'. RETURN. ENDIF.
        IF part( words = <step>-words pos = 2 ) = 'RESUMABLE' OR part( words = <step>-words pos = 2 ) = 'SHORTDUMP'.
          current_path-uncertain = abap_true. partial( 'EXCEPTION_DISPATCH_UNKNOWN' ).
        ELSE.
          <step>-event-effect = 'EXCEPTION_NO_NORMAL_FALLTHROUGH'.
          CLEAR current_path. partial( 'EXCEPTION_DESTINATION_UNVERIFIED' ).
        ENDIF.
      WHEN 'STOP' OR 'LEAVE' OR 'REJECT' OR 'RESUME' OR 'INCLUDE'.
        current_path-uncertain = abap_true. partial( 'NONLOCAL_TRANSFER_UNVERIFIED' ).
      WHEN 'MESSAGE'.
        IF <step>-event-effect <> 'FORMAT_INTO'. current_path-uncertain = abap_true. ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD close_frame.
    ASSIGN frames[ lines( frames ) ] TO FIELD-SYMBOL(<f>).
    " 多轮迭代保留入口与可见写点。跨轮依赖、异常分派及 AT 控制级不作唯一值推断。
    IF answer-symbol IS NOT INITIAL AND <f>-single_pass IS INITIAL AND <f>-opener <> 'IF' AND <f>-opener <> 'CASE'.
      IF current_path-live = abap_true.
        add_values( EXPORTING incoming = current_path-vals CHANGING bag = <f>-entry-vals ).
        add_values( EXPORTING incoming = current_path-rc CHANGING bag = <f>-entry-rc ).
      ENDIF.
      IF NOT ( <f>-opener = 'DO' AND part( words = steps[ <f>-first_step - 1 ]-words pos = 2 ) = '0' ).
        <f>-entry-vals-gap = abap_true. <f>-entry-rc-gap = abap_true.
        CLEAR: <f>-entry-produced, <f>-entry-outcome, <f>-entry-rc_line.
      ENDIF.
    ENDIF.
    CASE <f>-opener.
      WHEN 'IF' OR 'CASE'.
        " 未写 ELSE 或 WHEN OTHERS 时，所有判断均未命中也是一个前驱。
        IF current_path-live = abap_true. ADD 1 TO <f>-fallthroughs. ENDIF.
        IF <f>-pending-live = abap_true. ADD 1 TO <f>-fallthroughs. ENDIF.
        IF <f>-fallthroughs > 1.
          join_note = |{ <f>-id } → { closing } 多个分支在此合流，不能归为单一分支，变量值可能不同。|.
        ENDIF.
        merge( EXPORTING incoming = <f>-pending CHANGING aggregate = <f>-joined ).
        merge( EXPORTING incoming = <f>-joined CHANGING aggregate = current_path ).
      WHEN 'TRY' OR 'CATCH'.
        " CATCH 前已合并成功臂及前面的处理臂。保留这些候选，异常分派仍然不确定。
        merge( EXPORTING incoming = <f>-joined CHANGING aggregate = <f>-entry ).
        current_path = <f>-entry. current_path-uncertain = abap_true.
      WHEN OTHERS.
        " 零次或多次循环不能把某一轮的条件当成循环后的必要条件。
        IF <f>-single_pass = abap_true.
          merge( EXPORTING incoming = <f>-joined CHANGING aggregate = current_path ).
          DATA(opening) = <f>-first_step - 1.
          DELETE TABLE current_path-terms WITH TABLE KEY table_line = opening.
        ELSEIF <f>-endless = abap_true.
          " 无次数 DO 只有显式退出才有正常后继，条件只在实际退出的那一轮成立。
          IF <f>-joined-live = abap_true.
            current_path = <f>-joined.
            opening = <f>-first_step - 1.
            DELETE TABLE current_path-terms WITH TABLE KEY table_line = opening.
          ELSE.
            current_path = <f>-entry. current_path-uncertain = abap_true.
            partial( 'NO_STRUCTURED_LOOP_EXIT' ).
          ENDIF.
        ELSEIF <f>-positive = abap_true.
          IF current_path-live = abap_true OR <f>-joined-live = abap_true.
            current_path = <f>-entry. current_path-uncertain = abap_true.
            partial( 'MULTIPLE_ITERATIONS_UNRESOLVED' ).
          ENDIF.
        ELSE.
          current_path = <f>-entry.
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD expose_path.
    DATA p TYPE ty_path.
    IF block-kind = 'FRAGMENT' OR line_exists( answer-issues[ table_line = 'UNBALANCED_CONTROL_CONTEXT' ] )
      OR line_exists( answer-issues[ table_line = 'NATIVE_SQL_SKIPPED' ] ).
      p-reachability = 'UNKNOWN'. p-partial = abap_true.
    ELSE.
      p-reachability = COND #( WHEN path-uncertain = abap_true THEN 'UNKNOWN'
                               WHEN path-live IS INITIAL THEN 'NO_NORMAL_PATH' ELSE 'STATIC_POSSIBLE' ).
      p-partial = path-uncertain.
      IF line_exists( answer-issues[ table_line = 'MACRO_OR_TEST_SKIPPED' ] ) OR
        line_exists( answer-issues[ table_line = 'UNCLASSIFIED_STATEMENT' ] ).
        p-reachability = 'UNKNOWN'. p-partial = abap_true.
      ENDIF.
      LOOP AT path-terms INTO DATA(term).
        DATA(idx) = abs( term ).
        READ TABLE steps INDEX idx ASSIGNING FIELD-SYMBOL(<origin>).
        IF sy-subrc <> 0. p-partial = abap_true. CONTINUE. ENDIF.
        DATA(op) = <origin>-words[ 1 ].
        DATA(key) = |{ op }@{ <origin>-event-line }:{ <origin>-event-col }|.
        record_context( key ).
        READ TABLE answer-guard_sites WITH TABLE KEY id = key INTO DATA(site).
        IF sy-subrc <> 0. p-partial = abap_true. CONTINUE. ENDIF.
        IF site-statement CP '*...'.
          p-partial = abap_true. p-reachability = 'UNKNOWN'. CONTINUE.
        ENDIF.
        DATA(outcome) = COND string( WHEN term > 0 THEN 'TRUE' ELSE 'FALSE' ).
        IF op = 'LOOP' OR op = 'DO' OR op = 'WHILE' OR op = 'PROVIDE' OR op = 'SELECT'. outcome = 'IN_ITERATION'. ENDIF.
        IF op = 'WHEN'.
          outcome = COND #( WHEN term > 0 THEN 'MATCH' ELSE 'NO_MATCH' ).
          record_context( <origin>-event-guards ).
        ENDIF.
        APPEND |{ outcome } { key }| TO p-required.
      ENDLOOP.
    ENDIF.
    IF p-reachability = 'STATIC_POSSIBLE' AND p-partial IS INITIAL.
      p-joined_at = path-joined_at.
    ENDIF.
    READ TABLE answer-paths WITH KEY reachability = p-reachability required = p-required partial = p-partial
      joined_at = p-joined_at INTO DATA(existing).
    IF sy-subrc = 0. id = existing-id. RETURN. ENDIF.
    id = lines( answer-paths ) + 1. p-id = id. APPEND p TO answer-paths.
  ENDMETHOD.

  METHOD static_target.
    " 只接受可按原名回读的语句。不解析动态目标、外部 PERFORM、异步或更新任务。
    DATA(op) = part( words = words pos = 1 ).
    DATA(two) = part( words = words pos = 2 ).
    DATA(three) = part( words = words pos = 3 ).
    IF op = 'PERFORM'.
      CHECK three IS INITIAL OR three = 'TABLES' OR three = 'USING' OR three = 'CHANGING'.
      FIND REGEX '^[A-Z_/][A-Z0-9_/]*$' IN two.
      IF sy-subrc = 0. name = two. ENDIF.
    ELSEIF op = 'CALL'.
      DATA(four) = part( words = words pos = 4 ).
      CHECK four IS INITIAL OR four = 'EXPORTING' OR four = 'IMPORTING' OR four = 'CHANGING'
        OR four = 'EXCEPTIONS' OR four = 'RECEIVING' OR four = 'TABLES'.
      IF two = 'FUNCTION'.
        FIND REGEX `^'([A-Z_/][A-Z0-9_/]*)'$` IN three IGNORING CASE SUBMATCHES name.
      ELSEIF two = 'METHOD' AND three <> 'OF'.
        " 保留接收者及接口限定名，只证明调用点，不能据此推定运行时的实现类。
        FIND REGEX '^([A-Z_/][A-Z0-9_/]*(=>|->))?([A-Z_/][A-Z0-9_/]*~)?[A-Z_/][A-Z0-9_/]*$' IN three.
        IF sy-subrc = 0. name = three. ENDIF.
      ENDIF.
    ENDIF.
    IF strlen( name ) > 96. CLEAR name. ENDIF.
  ENDMETHOD.

  METHOD bypasses.
    " 仅作过程内的条件旁证。与 events 的分页、符号匹配和条数独立，不证明实际执行。
    CHECK block-kind <> 'FRAGMENT' AND NOT line_exists( answer-issues[ table_line = 'UNBALANCED_CONTROL_CONTEXT' ] ).
    TYPES: BEGIN OF ty_choice, distance TYPE i, path TYPE ty_bypass, END OF ty_choice.
    DATA best TYPE STANDARD TABLE OF ty_choice WITH EMPTY KEY.
    DATA(count) = lines( steps ).
    " 逆序登记同一路径上的下一处直接调用。退出只可向上匹配本分支的共同前缀，
    " 不能横跨同级 ELSE/WHEN，也不能越过最内层循环的边界。
    TYPES: BEGIN OF ty_next, guards TYPE string, pos TYPE i, END OF ty_next.
    DATA sites TYPE HASHED TABLE OF ty_next WITH UNIQUE KEY guards.
    DO count TIMES.
      DATA(idx) = count + 1 - sy-index.
      READ TABLE steps INDEX idx ASSIGNING FIELD-SYMBOL(<s>).
      CHECK <s>-shared_row IS INITIAL.
      IF <s>-event-kind = 'CALL' AND <s>-dynamic IS INITIAL AND <s>-event-guards IS NOT INITIAL.
        <s>-site_name = static_target( <s>-words ).
        CHECK <s>-site_name IS NOT INITIAL.
        MODIFY TABLE sites FROM VALUE #( guards = <s>-event-guards pos = idx ).
        IF sy-subrc <> 0. INSERT VALUE #( guards = <s>-event-guards pos = idx ) INTO TABLE sites. ENDIF.
        CONTINUE.
      ENDIF.
      CHECK <s>-event-kind = 'EXIT_LOOP' AND <s>-closed = abap_true AND lines( <s>-words ) = 1
        AND <s>-owner_step > 0 AND <s>-owner_step < idx.
      READ TABLE steps INDEX <s>-owner_step ASSIGNING FIELD-SYMBOL(<root>).
      CHECK <root>-shared_row IS INITIAL AND <root>-event-kind = 'LOOP' AND <root>-event-end_line < <s>-event-line.
      DATA(op) = <root>-words[ 1 ].
      CHECK op = 'DO' OR op = 'LOOP' OR op = 'WHILE'.
      DATA(parent) = <s>-event-guards.
      DATA(best_pos) = count + 1.
      WHILE parent IS NOT INITIAL.
        READ TABLE sites WITH TABLE KEY guards = parent INTO DATA(found).
        IF sy-subrc = 0 AND found-pos < best_pos. best_pos = found-pos. ENDIF.
        REPLACE REGEX '[ ]*/[^/]*$' IN parent WITH ''.
        IF sy-subrc <> 0. EXIT. ENDIF.
      ENDWHILE.
      CHECK best_pos <= count AND best_pos > idx.
      READ TABLE steps INDEX best_pos ASSIGNING FIELD-SYMBOL(<site>).
      CHECK <s>-event-end_line < <site>-event-line AND <site>-event-end_line < <s>-closing_row.
      APPEND VALUE #( distance = abs( <s>-event-line - options-anchor_line )
        path = VALUE #( opening = <root>-event-line departure = <s>-event-line
          skipped = <site>-event-line closing = <s>-closing_row target = <site>-site_name closer = |END{ op }| ) ) TO best.
      SORT best BY distance path-departure.
      IF lines( best ) > 6. DELETE best INDEX 7. ENDIF.
    ENDDO.
    LOOP AT best INTO DATA(candidate). APPEND candidate-path TO answer-bypasses. ENDLOOP.
  ENDMETHOD.

  METHOD text_write.
    " 只认扫描器分出的操作数。列表输出没有写目标，拼接的多个输入不构成单一副本关系。
    DATA(w) = step-words.
    DATA(op) = w[ 1 ].
    DATA(first) = part( words = w pos = 2 ).
    DATA(target) = 0.
    CASE op.
      WHEN 'CONDENSE'.
        target = 2. step-src = first. step-uses_previous = abap_true.
        step-event-effect = 'IN_PLACE'.
      WHEN 'WRITE'.
        IF NOT line_exists( w[ table_line = 'TO' ] ).
          step-event-kind = 'WRITE'. step-event-effect = 'LIST_OUTPUT'. RETURN.
        ENDIF.
        CHECK part( words = w pos = 3 ) = 'TO' AND first NP '/*' AND first NP '(*' AND first <> 'AT'.
        target = 4. step-src = first. step-event-effect = 'FORMAT_INTO'.
      WHEN 'CONCATENATE'.
        LOOP AT w TRANSPORTING NO FIELDS WHERE table_line = 'INTO'.
          " 同名操作数与关键字不能唯一分开时仍按未知方向引用处理。
          IF target > 0. RETURN. ENDIF.
          target = sy-tabix + 1.
        ENDLOOP.
        CHECK target >= 4.
        step-event-effect = 'CONCATENATE_INTO'.
    ENDCASE.
    step-dst = clean( part( words = w pos = target ) ).
    IF step-dst IS INITIAL OR step-dst CP '(*'.
      CLEAR: step-src, step-dst, step-event-effect, step-uses_previous. RETURN.
    ENDIF.
    step-event-kind = op.
    step-event-target_operand = step-dst. step-event-source_operand = step-src.
    DATA(size) = strlen( step-dst ).
    LOOP AT w INTO DATA(term) FROM 2.
      DATA(idx) = sy-tabix.
      CHECK idx <> target AND idx <> target - 1.
      IF op = 'CONCATENATE'.
        IF idx < target.
          IF strlen( step-event-source_operand ) <= 160.
            IF step-event-source_operand IS INITIAL. step-event-source_operand = term.
            ELSE. step-event-source_operand = |{ step-event-source_operand } { term }|. ENDIF.
            IF strlen( step-event-source_operand ) > 160.
              step-event-source_operand = step-event-source_operand(160) && '...'.
            ENDIF.
          ENDIF.
        ELSE.
          CHECK w[ idx - 1 ] = 'BY'.
        ENDIF.
      ENDIF.
      " 原值可出现在任意输入、分隔符或偏移片段。新写点仍是正常继续时的最后写点。
      IF term = step-dst OR ( strlen( term ) > size AND term(size) = step-dst
         AND ( term+size(1) = '+' OR term+size(1) = '(' ) ).
        step-uses_previous = abap_true.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD classify.
    DATA(w) = step-words.
    DATA(op) = w[ 1 ].
    DATA(two) = part( words = w pos = 2 ).
    DATA(three) = part( words = w pos = 3 ).
    DATA kind TYPE string.
    DATA hint TYPE string.
    DATA(loop) = CONV abap_bool( boolc( line_exists( frames[ loop = abap_true ] ) ) ).
    " 关键字也可能是变量名，先处理普通赋值。
    IF two = '=' OR two = '?='.
      CLEAR op.
    ENDIF.
    CASE op.
      WHEN 'IF' OR 'ELSEIF' OR 'ELSE' OR 'CASE' OR 'WHEN' OR 'TRY' OR 'CATCH' OR 'CLEANUP'.
        kind = 'BRANCH'.
      WHEN 'AT'.
        kind = 'BRANCH'.
      WHEN 'DO' OR 'WHILE' OR 'LOOP' OR 'PROVIDE'.
        kind = 'LOOP'.
        IF op = 'LOOP' AND two = 'AT'. step-src = three. ENDIF.
      WHEN 'CHECK'.
        kind = 'CHECK_FALSE'.
        IF loop = abap_true. hint = 'next iteration'. ELSE. hint = 'leave processing block'. ENDIF.
      WHEN 'EXIT'.
        IF loop = abap_true. kind = 'EXIT_LOOP'. hint = 'verify continuation after loop'.
        ELSE. kind = 'EXIT_BLOCK'. ENDIF.
      WHEN 'RETURN' OR 'CONTINUE' OR 'STOP' OR 'REJECT' OR 'LEAVE' OR 'RAISE' OR 'RESUME'.
        kind = op.
      WHEN 'WRITE' OR 'CONDENSE' OR 'CONCATENATE'.
        text_write( CHANGING step = step ).
        kind = step-event-kind.
        IF kind IS INITIAL. kind = 'REFERENCE'. partial( 'TEXT_TARGET_UNVERIFIED' ). ENDIF.
        IF step-uses_previous = abap_true. hint = 'uses previous target'. ENDIF.
      WHEN 'MESSAGE'.
        kind = 'MESSAGE'.
        IF line_exists( w[ table_line = 'INTO' ] ).
          hint = 'format into field'. step-dst = part( words = w pos = line_index( w[ table_line = 'INTO' ] ) + 1 ).
        ELSE. hint = 'check message type and processing context'. ENDIF.
      WHEN 'CALL' OR 'PERFORM' OR 'SUBMIT'.
        kind = 'CALL'.
        DATA(fourth) = part( words = w pos = 4 ).
        IF op = 'CALL' AND two = 'FUNCTION' AND fourth = 'IN'
          AND part( words = w pos = 5 ) = 'UPDATE' AND part( words = w pos = 6 ) = 'TASK'.
          hint = 'registered for update'. kind = 'DEFERRED_CALL'.
        ELSEIF ( op = 'CALL' AND two = 'FUNCTION' AND ( fourth = 'DESTINATION' OR fourth = 'STARTING' OR fourth = 'IN' ) )
          OR ( op = 'PERFORM' AND three = 'ON' AND ( fourth = 'COMMIT' OR fourth = 'ROLLBACK' ) )
          OR ( op = 'SUBMIT' AND line_exists( w[ table_line = 'JOB' ] ) ).
          hint = 'check execution context'. kind = 'SPECIAL_CALL'.
        ENDIF.
        IF two CP '(*' OR three CP '(*' OR three CS '->(' OR three CS '=>(' OR
          ( two = 'FUNCTION' AND three NP '''*' ). step-dynamic = abap_true. ENDIF.
      WHEN 'CLEAR' OR 'FREE' OR 'REFRESH' OR 'UNASSIGN'.
        kind = 'RESET'. step-dst = two.
        IF two = 'MEMORY' OR two = 'OBJECT'. CLEAR step-dst. ENDIF.
      WHEN 'ASSIGN'.
        kind = 'ALIAS'. step-src = two. step-dst = after( words = w marker = 'TO' ).
        IF two CP '(*' OR two = 'COMPONENT' OR two = 'TABLE'. step-dynamic = abap_true. CLEAR step-src. ENDIF.
      WHEN 'COMPUTE'.
        IF three = '='.
          kind = 'ASSIGNMENT'. step-dst = two.
          IF lines( w ) = 4. step-src = w[ 4 ]. ENDIF.
        ELSE. kind = 'REFERENCE'. ENDIF.
      WHEN 'MOVE' OR 'MOVE-CORRESPONDING'.
        kind = op. step-src = two. step-dst = after( words = w marker = 'TO' ).
        IF op = 'MOVE-CORRESPONDING'. hint = 'verify common components'. ENDIF.
      WHEN 'APPEND' OR 'COLLECT'.
        kind = op. step-src = two. step-dst = after( words = w marker = 'TO' ).
        IF op = 'APPEND' AND two = 'LINES'.
          LOOP AT w INTO DATA(separator) WHERE table_line = 'TO'.
            step-dst = part( words = w pos = sy-tabix + 1 ).
          ENDLOOP.
        ENDIF.
        IF op = 'COLLECT'. step-dst = after( words = w marker = 'INTO' ). ENDIF.
        IF two = 'LINES'. step-src = after( words = w marker = 'OF' ). ENDIF.
        IF two = 'INITIAL'. CLEAR step-src. ENDIF.
      WHEN 'READ'.
        IF two = 'TABLE'. kind = 'READ_TABLE'. step-src = three. ELSE. kind = 'READ'. ENDIF.
      WHEN 'SELECT' OR 'FETCH'.
        kind = 'DB_READ'.
        step-dst = after( words = w marker = 'INTO' ).
        IF step-dst IS INITIAL. step-dst = after( words = w marker = 'APPENDING' ). ENDIF.
        hint = 'verify projection and host fields'.
      WHEN 'INSERT' OR 'MODIFY' OR 'DELETE' OR 'UPDATE'.
        kind = op. step-dst = two.
        IF two = 'TABLE'. step-dst = three. ENDIF.
        step-src = after( words = w marker = 'FROM' ).
        IF op = 'INSERT' AND line_exists( w[ table_line = 'INTO' ] ).
          step-src = two. step-dst = after( words = w marker = 'INTO' ).
          IF two = 'LINES'. step-src = after( words = w marker = 'OF' ). ENDIF.
          IF two = 'INITIAL'. CLEAR step-src. ENDIF.
        ENDIF.
        IF op = 'DELETE'.
          IF two = 'FROM'. step-dst = three.
          ELSEIF two = 'ADJACENT'. step-dst = step-src.
          ELSEIF two = 'DATASET' OR two = 'REPORT' OR two = 'MEMORY' OR two = 'DATABASE'.
            CLEAR step-dst.
          ENDIF.
          CLEAR step-src.
        ENDIF.
        hint = 'check table kind and key'.
      WHEN 'IMPORT' OR 'EXPORT' OR 'COMMIT' OR 'ROLLBACK' OR 'ENHANCEMENT' OR 'ENHANCEMENT-POINT'
        OR 'ENHANCEMENT-SECTION' OR 'INCLUDE' OR 'SET' OR 'AUTHORITY-CHECK'.
        kind = op.
      WHEN 'FORM' OR 'FUNCTION' OR 'METHOD' OR 'MODULE' OR 'ENDFORM' OR 'ENDFUNCTION' OR 'ENDMETHOD' OR 'ENDMODULE'.
        RETURN.
      WHEN 'DATA' OR 'TYPES' OR 'CONSTANTS' OR 'STATICS' OR 'FIELD-SYMBOLS'.
        kind = 'DECLARATION'.
      WHEN OTHERS.
        IF two = '=' OR two = '?='.
          kind = 'ASSIGNMENT'. step-dst = w[ 1 ].
          IF lines( w ) = 3. step-src = three. ELSE. hint = 'expression'. ENDIF.
        ELSEIF op CS '(' AND ( op CS '->' OR op CS '=>' OR op CP '*(' ).
          kind = 'CALL'.
          IF op CS '->(' OR op CS '=>('. step-dynamic = abap_true. ENDIF.
        ELSE.
          kind = 'REFERENCE'.
        ENDIF.
    ENDCASE.
    IF op = 'READ' OR op = 'LOOP'.
      step-dst = after( words = w marker = 'INTO' ).
      IF step-dst IS INITIAL. step-dst = after( words = w marker = 'ASSIGNING' ). ENDIF.
    ENDIF.
    IF step-dynamic = abap_true. hint = 'dynamic target unresolved'. issue( 'DYNAMIC_TARGET' ). ENDIF.
    step-src = clean( step-src ). step-dst = clean( step-dst ).
    IF step-src IS NOT INITIAL. hint = |{ hint } from { step-src }|. ENDIF.
    IF step-dst IS NOT INITIAL. hint = |{ hint } to { step-dst }|. ENDIF.
    step-event-relation = condense( hint ). step-event-kind = kind.
  ENDMETHOD.
  METHOD link_forms.
    " 入值来源优先，随后按原页规则补充其他调用。保留位置参数顺序，不猜测同名形参。
    CHECK answer-symbol <> 'SY-SUBRC' AND answer-symbol <> 'SYST-SUBRC'.
    DATA candidates TYPE STANDARD TABLE OF i WITH EMPTY KEY.
    DATA preferred LIKE candidates.
    LOOP AT steps ASSIGNING FIELD-SYMBOL(<s>) WHERE event-kind = 'CALL' AND write_kind = 'POSSIBLE_WRITEBACK'.
      DATA(pos) = sy-tabix.
      CHECK <s>-words[ 1 ] = 'PERFORM' AND <s>-dynamic IS INITIAL.
      IF pos = target_call. CONTINUE. ENDIF.
      IF line_exists( entry_calls[ table_line = pos ] ).
        INSERT pos INTO preferred INDEX 1. CONTINUE.
      ENDIF.
      CHECK line_exists( answer-events[ line = <s>-event-line col = <s>-event-col ] ).
      IF answer-anchor_status = 'EXACT_EVENT' AND <s>-event-line <= answer-target_event-line.
        INSERT pos INTO candidates INDEX 1.
      ELSE. APPEND pos TO candidates. ENDIF.
    ENDLOOP.
    IF target_call > 0 AND steps[ target_call ]-words[ 1 ] = 'PERFORM'
      AND steps[ target_call ]-dynamic IS INITIAL AND steps[ target_call ]-write_kind = 'POSSIBLE_WRITEBACK'.
      INSERT target_call INTO preferred INDEX 1.
    ENDIF.
    APPEND LINES OF candidates TO preferred.
    LOOP AT preferred INTO pos.
      IF sy-tabix > 6. state_gap( 'FORM_SITES_LIMIT_PAGE_OR_NARROW' ). EXIT. ENDIF.
      ASSIGN steps[ pos ] TO <s>.
      DATA ctx TYPE zcl_ai_call_hierarchy=>ty_context. CLEAR ctx.
      TRY.
          ctx = NEW zcl_ai_call_hierarchy( )->resolve_perform(
            physical = CONV #( answer-physical_include ) package_name = options-package_name
            source_sha256 = answer-source_sha256 call_line = <s>-event-line call_col = <s>-event-col ).
        CATCH cx_root. CLEAR ctx.
      ENDTRY.
      IF ctx-parameters_status <> 'POSITIONAL' OR ctx-definition_line <= 0 OR ctx-definition_sha256 IS INITIAL.
        state_gap( 'FORM_SIGNATURE_OR_TARGET_UNVERIFIED' ). CONTINUE.
      ENDIF.
      DATA(count) = 0.
      LOOP AT ctx-parameters INTO DATA(p).
        CHECK clean( p-actual ) = answer-symbol.
        ADD 1 TO count.
      ENDLOOP.
      IF count <> 1. state_gap( 'FORM_ACTUAL_NOT_UNIQUE' ). CONTINUE. ENDIF.
      INSERT VALUE #( pos = pos ctx = ctx ) INTO TABLE forms.
      LOOP AT ctx-parameters INTO p.
        CHECK clean( p-actual ) = answer-symbol.
        IF lines( answer-bindings ) >= 50. state_gap( 'BINDINGS_LIMIT' ). RETURN. ENDIF.
        " 普通 USING 也可按引用穿透。TABLES 要区分工作区和表体。
        APPEND VALUE #( call_line = <s>-event-line call_col = <s>-event-col line = p-line
          call_name = <s>-words[ 2 ] direction = p-section transfer = 'POSITIONAL_BY_REFERENCE'
          formal = p-formal actual = p-actual on_symbol = abap_true ) TO answer-bindings.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD callee_writes.
    " 在完整被调过程上取写入证据，分页提及数与返回时的状态不同。条件坐标属于被调方。
    hop-source_sha256 = answer-source_sha256.
    IF direction = 'EXPORTING'.
      hop-writeback = 'INPUT_ONLY'. RETURN.
    ENDIF.
    hop-writeback = 'NO_DIRECT_WRITE_PROVEN'.
    hop-entry_may_survive = boolc( line_exists( return_values-ids[ table_line = 0 ] ) OR return_values-gap = abap_true ).
    IF return_values-gap = abap_true OR answer-facts_partial = abap_true OR answer-issues IS NOT INITIAL
      OR return_values-ids IS INITIAL. hop-partial = abap_true. ENDIF.
    DATA used TYPE i.
    " 先保留正常返回时仍可能有效的写点，再补已被覆盖或返回关系不清的写点。
    DATA candidates TYPE STANDARD TABLE OF i WITH EMPTY KEY.
    DATA remaining TYPE STANDARD TABLE OF i WITH EMPTY KEY.
    LOOP AT steps ASSIGNING FIELD-SYMBOL(<s>) WHERE write_kind IS NOT INITIAL.
      DATA(idx) = sy-tabix.
      IF line_exists( return_values-ids[ table_line = idx ] ).
        APPEND idx TO candidates.
      ELSEIF lines( remaining ) < 9.
        APPEND idx TO remaining.
      ENDIF.
    ENDLOOP.
    APPEND LINES OF remaining TO candidates.
    LOOP AT candidates INTO idx.
      ASSIGN steps[ idx ] TO <s>.
      IF lines( hop-writes ) >= 8. hop-partial = abap_true. EXIT. ENDIF.
      DATA(pid) = expose_path( <s>-route ).
      DATA(path) = answer-paths[ pid ].
      IF path-reachability = 'NO_NORMAL_PATH'. CONTINUE. ENDIF.
      DATA(mode) = CONV string( 'NOT_ESTABLISHED_AT_RETURN' ).
      IF line_exists( return_values-ids[ table_line = idx ] ).
        mode = 'POSSIBLE_ON_NORMAL_RETURN'.
        hop-writeback = 'POSSIBLE_ON_NORMAL_RETURN'.
      ENDIF.
      IF path-partial = abap_true OR <s>-out_values-gap = abap_true OR path-reachability <> 'STATIC_POSSIBLE'.
        hop-partial = abap_true.
      ENDIF.
      LOOP AT path-required INTO DATA(term).
        SPLIT term AT space INTO DATA(sign) DATA(site_id).
        IF line_exists( hop-write_guards[ id = site_id ] ). CONTINUE. ENDIF.
        READ TABLE answer-guard_sites WITH TABLE KEY id = site_id INTO DATA(condition).
        IF sy-subrc <> 0 OR used + strlen( condition-statement ) > 1600 OR lines( hop-write_guards ) >= 14.
          hop-partial = abap_true. CONTINUE.
        ENDIF.
        INSERT condition INTO TABLE hop-write_guards.
        used = used + strlen( condition-statement ).
      ENDLOOP.
      APPEND VALUE #( line = <s>-event-line col = <s>-event-col action = <s>-write_kind
        statement = <s>-event-statement required = path-required on_return = mode reachability = path-reachability ) TO hop-writes.
    ENDLOOP.
    SORT hop-writes BY line col.
    IF hop-writes IS NOT INITIAL AND hop-writeback = 'NO_DIRECT_WRITE_PROVEN'.
      hop-writeback = 'WRITE_AT_RETURN_UNVERIFIED'. hop-partial = abap_true.
    ENDIF.
    IF direction = 'TABLES'.
      hop-writeback = 'TABLE_BODY_VS_HEADER_UNVERIFIED'. hop-partial = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD next_observation.
    " 调用之后同一实参的第一个可见观察点。条件写回、再调用或发生覆盖时不能直接等同两端值。
    DATA(first) = pos + 1.
    LOOP AT steps ASSIGNING FIELD-SYMBOL(<s>) FROM first.
      CHECK <s>-route-live = abap_true AND line_exists( <s>-route-vals-ids[ table_line = pos ] ).
      CHECK <s>-write_kind IS NOT INITIAL OR line_exists( <s>-words[ table_line = answer-symbol ] ).
      observation = <s>-event.
      observation-path_id = expose_path( <s>-route ).
      IF <s>-write_kind IS NOT INITIAL. observation-relation = <s>-write_kind.
      ELSE. observation-relation = 'POSSIBLE_NEXT_USE'. ENDIF.
      READ TABLE answer-observations WITH KEY producer = pos line = observation-line col = observation-col INTO DATA(use).
      IF sy-subrc = 0. observation-relation = use-basis. ENDIF.
      RETURN.
    ENDLOOP.
  ENDMETHOD.

  METHOD function_parameters.
    " 仅取已获准的活动本地函数接口，不读默认值或业务值。未知、越包或不完整均不推断。
    CHECK target IS NOT INITIAL AND strlen( target ) <= 30.
    DATA(repo) = NEW zcl_ai_repository( ).
    DATA(found) = repo->get_object_info( input = VALUE #( object_type = 'FUNC' object_name = target package_name = options-package_name )
      iv_include_transactions = abap_false iv_adt_lookup = abap_false ).
    CHECK found-status = 'OK' AND lines( found-objects ) = 1.
    DATA(info) = found-objects[ 1 ].
    CHECK info-object_type = 'FUNC' AND info-object_name = target AND info-source_status = 'READABLE'
      AND ( options-package_name IS INITIAL OR options-package_name = info-package_name )
      AND info-physical_include IS NOT INITIAL AND zcl_ai_repository=>may_read_program( CONV #( info-physical_include ) ) = abap_true.
    DATA(f) = CONV tfdir-funcname( target ).
    SELECT parameter paramtype structure reference table_of line_of INTO TABLE params UP TO 257 ROWS FROM fupararef
      WHERE funcname = f AND r3state = 'A' ORDER BY paramtype parameter.
    IF lines( params ) > 256. CLEAR params. ENDIF.
  ENDMETHOD.

  METHOD check_calls.
    " 复用本次追踪已选的前六个绑定。只复用声明，不共享调用点、实参或后续语句。
    TYPES: BEGIN OF ty_decl, name TYPE string, params TYPE ty_parameters, END OF ty_decl.
    DATA declarations TYPE HASHED TABLE OF ty_decl WITH UNIQUE KEY name.
    LOOP AT selected INTO DATA(pair) TO 6.
      CHECK NOT line_exists( answer-interfaces[ call_line = pair-call_line call_col = pair-call_col ] ).
      READ TABLE steps WITH KEY event-line = pair-call_line event-col = pair-call_col ASSIGNING FIELD-SYMBOL(<s>).
      DATA(pos) = sy-tabix.
      CHECK sy-subrc = 0 AND <s>-route-live = abap_true AND <s>-event-kind = 'CALL' AND <s>-dynamic IS INITIAL
        AND <s>-shared_row IS INITIAL AND lines( <s>-words ) >= 4 AND <s>-words[ 1 ] = 'CALL' AND <s>-words[ 2 ] = 'FUNCTION'
        AND ( <s>-words[ 4 ] = 'EXPORTING' OR <s>-words[ 4 ] = 'IMPORTING' OR <s>-words[ 4 ] = 'TABLES' OR <s>-words[ 4 ] = 'CHANGING' ).
      DATA(target) = to_upper( static_target( <s>-words ) ).
      CHECK target IS NOT INITIAL.
      READ TABLE declarations WITH TABLE KEY name = target ASSIGNING FIELD-SYMBOL(<decl>).
      IF sy-subrc <> 0.
        INSERT VALUE #( name = target ) INTO TABLE declarations ASSIGNING <decl>.
        TRY.
            <decl>-params = function_parameters( target ).
          CATCH cx_root.
            CLEAR <decl>-params.
        ENDTRY.
      ENDIF.
      DATA(site) = check_interface( pos = pos signature = <decl>-params ).
      site-target = target.
      IF site-status = 'CONFLICT'.
        state_gap( 'INTERFACE_CONFLICT' ).
        LOOP AT answer-states ASSIGNING FIELD-SYMBOL(<state>) WHERE line = site-call_line AND col = site-call_col.
          <state>-incomplete = abap_true.
          IF <state>-action = 'POSSIBLE_WRITEBACK'. <state>-action = 'CALL_RETURN_UNVERIFIED'. ENDIF.
        ENDLOOP.
        LOOP AT answer-origins ASSIGNING FIELD-SYMBOL(<origin>) WHERE id = pos AND action = 'POSSIBLE_WRITEBACK'.
          <origin>-action = 'CALL_RETURN_UNVERIFIED'.
        ENDLOOP.
      ENDIF.
      " 长调用完整核对，回执优先保留焦点、多重绑定与冲突。原始所有已解析实参仍在 bindings。
      IF lines( site-checks ) > 6.
        LOOP AT site-checks ASSIGNING FIELD-SYMBOL(<c>).
          CHECK <c>-direction_check = 'MATCH' AND <c>-shape_check <> 'CONFLICT' AND <c>-repeated <= 1
            AND refers( token = clean( <c>-actual ) symbol = answer-symbol ) = abap_false.
          DELETE site-checks. ADD 1 TO site-omitted.
        ENDLOOP.
      ENDIF.
      APPEND site TO answer-interfaces.
    ENDLOOP.
  ENDMETHOD.

  METHOD check_interface.
    ASSIGN steps[ pos ] TO FIELD-SYMBOL(<s>).
    CHECK sy-subrc = 0.
    site-call_line = <s>-event-line. site-call_col = <s>-event-col.
    site-exceptions = boolc( line_exists( <s>-words[ table_line = 'EXCEPTIONS' ] ) ).
    " 复用既有返回码到达集合；多来源只指明候选，不能把返回码检查等同于消息消费。
    DATA(next) = pos + 1.
    LOOP AT steps ASSIGNING FIELD-SYMBOL(<later>) FROM next.
      CHECK <later>-route-live = abap_true AND line_exists( <later>-route-rc-ids[ table_line = pos ] )
        AND ( <later>-words[ 1 ] = 'IF' OR <later>-words[ 1 ] = 'CHECK' OR <later>-words[ 1 ] = 'CASE' )
        AND ( line_exists( <later>-words[ table_line = 'SY-SUBRC' ] ) OR line_exists( <later>-words[ table_line = 'SYST-SUBRC' ] ) ).
      site-subrc_line = <later>-event-line.
      site-subrc_basis = COND #( WHEN lines( <later>-route-rc-ids ) = 1 AND <later>-route-rc-gap IS INITIAL
                                THEN 'STATIC_ORIGIN' ELSE 'POSSIBLE_ORIGIN' ).
      EXIT.
    ENDLOOP.
    site-status = 'UNVERIFIED'.
    CHECK signature IS NOT INITIAL.
    site-basis = 'FUPARAREF_ACTIVE_STATIC'.
    site-status = 'DIRECTIONS_CHECKED'.
    DATA total TYPE i.
    LOOP AT <s>-words INTO DATA(token) FROM 4.
      IF token = 'EXCEPTIONS'. EXIT. ENDIF.
      IF token = '='. ADD 1 TO total. ENDIF.
    ENDLOOP.
    LOOP AT answer-bindings INTO DATA(pair) WHERE call_line = site-call_line AND call_col = site-call_col.
      DATA(item) = VALUE ty_check( formal = pair-formal actual = pair-actual direction = pair-direction
        direction_check = 'UNKNOWN' shape_check = 'UNKNOWN' ).
      READ TABLE signature INTO DATA(param) WITH KEY parameter = pair-formal.
      IF sy-subrc = 0 AND param-paramtype CA 'IECT'.
        item-declared = param-paramtype.
        DATA(expected) = SWITCH string( param-paramtype WHEN 'I' THEN 'EXPORTING' WHEN 'E' THEN 'IMPORTING'
                          WHEN 'C' THEN 'CHANGING' WHEN 'T' THEN 'TABLES' ).
        item-direction_check = COND #( WHEN pair-direction = expected THEN 'MATCH' ELSE 'CONFLICT' ).
        item-passing = COND #( WHEN param-paramtype = 'T' OR param-ref = 'X' THEN 'REFERENCE'
                               WHEN param-ref IS INITIAL THEN 'VALUE' ELSE 'UNKNOWN' ).
        check_operand( EXPORTING pos = pos param = param CHANGING item = item ).
        IF param-paramtype = 'I'.
          item-normal_flow = 'INPUT_ONLY'. item-exception_flow = 'NO_OUTPUT'.
        ELSEIF item-passing = 'VALUE'.
          item-normal_flow = COND #( WHEN param-paramtype = 'E' THEN 'INITIAL_THEN_COPY_OUT' ELSE 'COPY_IN_OUT' ).
          item-exception_flow = 'NO_COPY_OUT'.
        ELSEIF item-passing = 'REFERENCE'.
          item-normal_flow = 'DIRECT_REFERENCE'. item-exception_flow = 'PRIOR_MUTATIONS_POSSIBLE'.
        ENDIF.
      ELSE.
        item-direction_check = 'NOT_DECLARED'.
      ENDIF.
      LOOP AT answer-bindings INTO DATA(other) WHERE call_line = site-call_line AND call_col = site-call_col.
        CHECK clean( other-actual ) = clean( item-actual ).
        ADD 1 TO item-repeated.
        IF other-formal <> item-formal AND other-direction <> 'EXPORTING' AND item-direction <> 'EXPORTING'.
          item-output_alias = abap_true.
        ENDIF.
      ENDLOOP.
      IF item-direction_check <> 'MATCH' OR item-shape_check = 'CONFLICT'. site-status = 'CONFLICT'. ENDIF.
      IF pair-direction <> 'EXPORTING'. observe_result( EXPORTING pos = pos CHANGING item = item ). ENDIF.
      APPEND item TO site-checks.
    ENDLOOP.
    IF site-status = 'CONFLICT'.
      " 冲突对整次调用生效。接收语句和后续引用都不能证明调用已经成功。
      LOOP AT site-checks ASSIGNING FIELD-SYMBOL(<item>).
        <item>-normal_flow = 'UNVERIFIED'. <item>-exception_flow = 'UNVERIFIED'.
      ENDLOOP.
    ELSEIF total <> lines( site-checks ) OR total = 0.
      site-status = 'PARTIAL_BINDINGS'.
    ENDIF.
  ENDMETHOD.

  METHOD declared_shape.
    " 仅核对已授权活动签名和本地声明共同给出的精确名称，未确认权限时连类型形态也不补。
    CHECK name IS NOT INITIAL AND strlen( name ) <= 30 AND name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/'.
    DATA key TYPE tadir.
    SELECT SINGLE object obj_name devclass FROM tadir INTO CORRESPONDING FIELDS OF key
      WHERE pgmid = 'R3TR' AND obj_name = name AND delflag = space AND ( object = 'TABL' OR object = 'TTYP' ).
    CHECK sy-subrc = 0 AND key-devclass IS NOT INITIAL AND ( options-package_name IS INITIAL OR options-package_name = key-devclass ).
    AUTHORITY-CHECK OBJECT 'S_DEVELOP' ID 'ACTVT' FIELD '03'
      ID 'DEVCLASS' FIELD key-devclass ID 'OBJTYPE' FIELD key-object ID 'OBJNAME' FIELD key-obj_name ID 'P_GROUP' DUMMY.
    CHECK sy-subrc = 0.
    DATA descr TYPE REF TO cl_abap_typedescr.
    CALL METHOD cl_abap_typedescr=>describe_by_name EXPORTING p_name = name RECEIVING p_descr_ref = descr EXCEPTIONS type_not_found = 1 OTHERS = 2.
    CHECK sy-subrc = 0 AND descr IS BOUND.
    IF key-object = 'TABL' AND descr->kind = cl_abap_typedescr=>kind_struct. shape = 'LINE'.
    ELSEIF key-object = 'TTYP' AND descr->kind = cl_abap_typedescr=>kind_table. shape = 'TABLE'. ENDIF.
  ENDMETHOD.

  METHOD check_operand.
    " 只判断形态。TYPE 沿类型声明、LIKE 沿数据声明。显式表体与裸表头分开。
    item-expected_shape = COND #( WHEN param-paramtype = 'T' OR param-tab = abap_true THEN 'TABLE'
                                   WHEN param-lin = abap_true THEN 'LINE' ELSE 'UNKNOWN' ).
    item-actual_shape = 'UNKNOWN'.
    DATA(name) = clean( item-actual ).
    DATA(body) = CONV abap_bool( boolc( item-actual = name && '[]' ) ).
    DATA: is_type TYPE abap_bool, nested TYPE abap_bool, shadow TYPE abap_bool, limit TYPE i, at_decl TYPE i.
    limit = pos - 1.
    DO 4 TIMES.
      IF name IS INITIAL OR name CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/'. RETURN. ENDIF.
      CLEAR: at_decl, shadow.
      IF limit > 0.
        LOOP AT steps ASSIGNING FIELD-SYMBOL(<d>) TO limit WHERE event-kind = 'DECLARATION'.
          DATA(w) = <d>-words.
          CHECK lines( w ) >= 2.
          IF w[ 2 ] = 'BEGIN' AND part( words = w pos = 4 ) = name. RETURN. ENDIF.
          IF <d>-shared_row = abap_true AND line_exists( w[ table_line = name ] ). RETURN. ENDIF.
          CHECK w[ 2 ] = name.
          IF is_type = abap_true AND w[ 1 ] <> 'TYPES'. CONTINUE. ENDIF.
          IF is_type = abap_false AND w[ 1 ] = 'TYPES'. shadow = abap_true. CONTINUE. ENDIF.
          IF at_decl > 0 OR lines( w ) < 4. RETURN. ENDIF.
          at_decl = sy-tabix.
        ENDLOOP.
      ENDIF.
      IF at_decl = 0.
        " 声明链必须从当前实参出发，且最后才允许用接口中同名的活动字典类型作旁证。
        IF item-declaration_line = 0 OR param-structure <> name OR param-lin = abap_true OR shadow = abap_true. RETURN. ENDIF.
        DATA(shape) = declared_shape( name ).
        IF shape = 'LINE'.
          IF nested = abap_true.
            IF item-expected_shape = 'UNKNOWN'. item-expected_shape = 'NAMED_TYPE'. ENDIF.
          ELSEIF item-expected_shape = 'TABLE' AND body = abap_false.
            item-actual_shape = 'LINE_BY_NAME'.
          ENDIF.
        ELSEIF shape = 'TABLE' AND nested = abap_false AND is_type = abap_true.
          item-actual_shape = 'TABLE'.
          " 表类型名不能单独证明行类型或嵌套层数相同。
          IF item-expected_shape = 'TABLE'. RETURN. ENDIF.
        ENDIF.
        EXIT.
      ENDIF.
      ASSIGN steps[ at_decl ] TO <d>.
      IF nested = abap_true. RETURN. ENDIF.
      w = <d>-words.
      IF w[ 1 ] <> 'TYPES' AND w[ 1 ] <> 'DATA' AND w[ 1 ] <> 'STATICS'. RETURN. ENDIF.
      IF item-declaration_line = 0. item-declaration_line = <d>-event-line. ENDIF.
      IF w[ 3 ] <> 'TYPE' AND w[ 3 ] <> 'LIKE'. RETURN. ENDIF.
      is_type = boolc( w[ 3 ] = 'TYPE' ).
      IF line_exists( w[ table_line = 'OCCURS' ] ) OR line_exists( w[ table_line = 'HEADER' ] ).
        IF body = abap_false. RETURN. ENDIF.
        item-actual_shape = 'TABLE'.
      ENDIF.
      limit = at_decl - 1.
      DATA(idx) = 4.
      IF w[ 4 ] = 'STANDARD' OR w[ 4 ] = 'HASHED' OR w[ 4 ] = 'SORTED'. ADD 1 TO idx. ENDIF.
      IF part( words = w pos = idx ) = 'TABLE' AND part( words = w pos = idx + 1 ) = 'OF'.
        item-actual_shape = 'TABLE'.
        IF item-expected_shape <> 'UNKNOWN' OR is_type = abap_false. EXIT. ENDIF.
        name = part( words = w pos = idx + 2 ).
        nested = abap_true.
      ELSEIF lines( w ) = 4.
        name = clean( w[ 4 ] ).
        IF w[ 4 ] = name && '[]'. body = abap_true. ENDIF.
      ELSE.
        " LINE OF 的行仍可能是内表。未解析嵌套声明时保留未知。
        EXIT.
      ENDIF.
    ENDDO.
    IF item-expected_shape <> 'UNKNOWN' AND item-actual_shape <> 'UNKNOWN'.
      item-shape_check = COND #( WHEN ( item-actual_shape = 'TABLE' AND item-expected_shape = 'TABLE' )
                               OR ( item-actual_shape <> 'TABLE' AND item-expected_shape = 'LINE' ) THEN 'MATCH' ELSE 'CONFLICT' ).
    ENDIF.
  ENDMETHOD.

  METHOD observe_result.
    " 仅报告词法上第一次可见的使用或覆盖，保留位置供复核，不据此断言运行时采用该结果。
    DATA(operand) = clean( item-actual ).
    DATA(first) = pos + 1.
    item-first_use = 'NOT_SEEN'.
    LOOP AT steps ASSIGNING FIELD-SYMBOL(<s>) FROM first.
      CHECK <s>-route-live = abap_true.
      LOOP AT <s>-words INTO DATA(word) FROM 2.
        DATA(i) = sy-tabix.
        IF <s>-event-kind = 'CALL' AND part( words = <s>-words pos = i + 1 ) = '='. CONTINUE. ENDIF.
        CHECK refers( token = clean( word ) symbol = operand ) = abap_true.
        item-use_line = <s>-event-line.
        CASE <s>-words[ 1 ].
          WHEN 'IF' OR 'CHECK' OR 'CASE' OR 'ELSEIF' OR 'WHILE'. item-first_use = 'TEST'.
          WHEN 'CLEAR' OR 'FREE' OR 'REFRESH'.
            item-first_use = COND #( WHEN word = item-actual THEN 'RESET' ELSE 'PARTIAL_OR_ALIAS' ).
          WHEN 'CALL' OR 'PERFORM'.
            item-first_use = 'NEXT_CALL'.
            " 只按现成的命名绑定语法区分输入转传和再次接收，不把后一次输出当作消费。
            DATA(direction) = CONV string( '' ).
            LOOP AT <s>-words INTO DATA(part_name) FROM 4 TO i.
              IF part_name = 'EXPORTING' OR part_name = 'CHANGING' OR part_name = 'TABLES' OR part_name = 'IMPORTING'.
                direction = part_name.
              ENDIF.
            ENDLOOP.
            IF i > 1 AND <s>-words[ i - 1 ] = '='.
              IF direction = 'EXPORTING'. item-first_use = 'FORWARDED_INPUT'.
              ELSEIF direction = 'IMPORTING'. item-first_use = 'NEXT_RECEIVER'. ENDIF.
            ENDIF.
          WHEN 'LOOP' OR 'READ'.
            item-first_use = COND #( WHEN i = 3 AND ( <s>-words[ 2 ] = 'TABLE' OR <s>-words[ 2 ] = 'AT' )
                                     THEN 'TABLE_ACCESS' ELSE 'MENTION' ).
          WHEN OTHERS.
            IF clean( <s>-dst ) = operand AND word = item-actual AND <s>-src <> word AND <s>-event-kind = 'MOVE'.
              item-first_use = 'OVERWRITE'.
            ELSEIF <s>-event-kind = 'ASSIGNMENT' OR <s>-event-kind = 'MOVE'.
              item-first_use = 'READ_OPERAND'.
            ELSE.
              item-first_use = 'MENTION'.
            ENDIF.
        ENDCASE.
        RETURN.
      ENDLOOP.
      IF lines( <s>-words ) >= 3 AND <s>-words[ 2 ] = '=' AND clean( <s>-words[ 1 ] ) = operand.
        item-use_line = <s>-event-line. item-first_use = 'OVERWRITE'. RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD follow_calls.
    " 最多一层。子过程使用同一读取服务和包约束。缓存仅在本次请求内复用同一被调过程的同一形参。
    TYPES: BEGIN OF ty_seen,
             obj TYPE string, formal TYPE string, direction TYPE string, snapshot TYPE ty_hop,
           END OF ty_seen.
    DATA cache TYPE HASHED TABLE OF ty_seen WITH UNIQUE KEY obj formal direction.
    DATA selected TYPE ty_bindings.
    LOOP AT answer-bindings INTO DATA(b) WHERE on_symbol = abap_true.
      CHECK b-transfer = 'POSITIONAL_BY_REFERENCE' OR b-transfer = 'BIDIRECTIONAL' OR b-transfer = 'TO_CALLER'.
      APPEND b TO selected.
    ENDLOOP.
    IF answer-anchor_status = 'EXACT_EVENT' AND lines( selected ) > 1.
      " 锚点本身和紧邻前驱优先。按调用语句坐标排序，避免缓存命中后复用另一个调用处的后续检查。
      DATA ranked TYPE ty_bindings.
      SORT selected BY call_line DESCENDING call_col DESCENDING.
      LOOP AT selected INTO DATA(pre) WHERE call_line < answer-target_event-line
        OR ( call_line = answer-target_event-line AND call_col <= answer-target_event-col ). APPEND pre TO ranked. ENDLOOP.
      SORT selected BY call_line call_col.
      LOOP AT selected INTO pre WHERE call_line > answer-target_event-line
        OR ( call_line = answer-target_event-line AND call_col > answer-target_event-col ). APPEND pre TO ranked. ENDLOOP.
      CLEAR selected.
      DATA others TYPE ty_bindings.
      LOOP AT ranked INTO pre.
        DATA(site_id) = line_index( steps[ event-line = pre-call_line event-col = pre-call_col ] ).
        IF line_exists( entry_calls[ table_line = site_id ] ) AND clean( pre-actual ) = answer-symbol.
          APPEND pre TO selected.
        ELSE.
          APPEND pre TO others.
        ENDIF.
      ENDLOOP.
      APPEND LINES OF others TO selected.
    ENDIF.
    LOOP AT answer-bindings INTO b WHERE on_symbol = abap_true.
      CHECK b-transfer <> 'POSITIONAL_BY_REFERENCE' AND b-transfer <> 'BIDIRECTIONAL' AND b-transfer <> 'TO_CALLER'.
      APPEND b TO selected.
    ENDLOOP.
    " 仅在六个跟踪位置挤掉了新的本地函数调用点时重排。接口核对与子过程追踪仍共用前六个绑定。
    IF lines( selected ) > 6.
      DATA first_at_site TYPE ty_bindings.
      DATA repeated_at_site TYPE ty_bindings.
      DATA displaced_call TYPE abap_bool.
      LOOP AT selected INTO b.
        DATA(slot) = sy-tabix.
        IF line_exists( first_at_site[ call_line = b-call_line call_col = b-call_col ] ).
          APPEND b TO repeated_at_site. CONTINUE.
        ENDIF.
        IF slot > 6 AND displaced_call IS INITIAL AND b-call_name CP '''*'''.
          READ TABLE steps WITH KEY event-line = b-call_line event-col = b-call_col ASSIGNING FIELD-SYMBOL(<missed>).
          IF sy-subrc = 0 AND <missed>-route-live = abap_true AND <missed>-event-kind = 'CALL'
            AND <missed>-words[ 2 ] = 'FUNCTION' AND <missed>-dynamic IS INITIAL AND <missed>-shared_row IS INITIAL.
            displaced_call = abap_true.
          ENDIF.
        ENDIF.
        IF target_call > 0 AND b-call_line = answer-target_event-line AND b-call_col = answer-target_event-col.
          INSERT b INTO first_at_site INDEX 1.
        ELSE.
          APPEND b TO first_at_site.
        ENDIF.
      ENDLOOP.
      IF displaced_call = abap_true.
        IF lines( first_at_site ) > 6. state_gap( 'CALL_SITES_PARTIAL' ). ENDIF.
        selected = first_at_site. APPEND LINES OF repeated_at_site TO selected.
      ENDIF.
    ENDIF.
    check_calls( selected ).
    IF answer-interfaces IS NOT INITIAL.
      answer-message = answer-message && ' first_use 仅是第一次词法提及。'.
      refine_calls( ).
    ENDIF.
    LOOP AT selected INTO b.
      IF lines( answer-hops ) >= 6. state_gap( 'CALL_HOPS_PARTIAL' ). EXIT. ENDIF.
      DATA(hop) = VALUE ty_hop( call_line = b-call_line call_col = b-call_col binding_line = b-line formal = b-formal
        actual = b-actual transfer = b-transfer status = 'TARGET_UNVERIFIED' ).
      READ TABLE steps WITH KEY event-line = b-call_line event-col = b-call_col ASSIGNING FIELD-SYMBOL(<site>).
      DATA(pos) = sy-tabix.
      IF sy-subrc <> 0 OR <site>-event-kind <> 'CALL' OR <site>-route-live IS INITIAL.
        hop-status = 'EXECUTION_CONTEXT_UNVERIFIED'.
      ELSEIF line_exists( answer-interfaces[ call_line = b-call_line call_col = b-call_col status = 'CONFLICT' ] ).
        " 冲突影响整次调用，不凭调用语句报告子程序写回，原过程入值仍保留为候选。
        hop-status = 'INTERFACE_CONFLICT'. hop-writeback = 'NORMAL_RETURN_UNVERIFIED'.
      ELSEIF clean( b-actual ) <> answer-symbol.
        hop-status = 'COMPONENT_MAPPING_UNVERIFIED'.
      ELSE.
        DATA(obj) = b-call_name.
        DATA(kind) = CONV string( '' ).
        DATA(req) = VALUE ty_input( package_name = options-package_name symbol = b-formal max_results = 1 ).
        DATA digest TYPE string. CLEAR digest.
        IF b-transfer = 'POSITIONAL_BY_REFERENCE'.
          DATA(ctx) = forms[ pos = pos ]-ctx.
          kind = 'FORM'.
          req-object_type = COND #( WHEN ctx-main_program = ctx-definition_include THEN 'PROG' ELSE 'INCL' ).
          req-object_name = ctx-definition_include. req-anchor_line = ctx-definition_line.
          digest = ctx-definition_sha256.
        ELSE.
          REPLACE FIRST OCCURRENCE OF REGEX '\($' IN obj WITH ''.
          FIND REGEX `^'[A-Z_/][A-Z0-9_/]*'$` IN obj IGNORING CASE.
          IF sy-subrc = 0.
            REPLACE ALL OCCURRENCES OF '''' IN obj WITH ''. obj = to_upper( obj ). kind = 'FUNC'.
          ELSE.
            FIND REGEX '^[A-Z_/][A-Z0-9_/]*=>[A-Z_/][A-Z0-9_/]*$' IN obj.
            IF sy-subrc = 0. kind = 'METH'. ENDIF.
          ENDIF.
          req-object_type = kind. req-object_name = obj.
        ENDIF.
        IF kind IS NOT INITIAL.
          DATA(key) = |{ kind }:{ req-object_name }:{ req-anchor_line }:{ digest }:{ obj }|.
          READ TABLE cache WITH TABLE KEY obj = key formal = b-formal direction = b-direction INTO DATA(seen).
          IF sy-subrc = 0.
            hop = seen-snapshot.
            hop-call_line = b-call_line. hop-call_col = b-call_col. hop-binding_line = b-line.
            hop-actual = b-actual. hop-transfer = b-transfer.
          ELSEIF lines( cache ) >= 6.
            hop-status = 'TARGET_LIMIT'.
          ELSE.
            TRY.
                DATA(child) = NEW zcl_ai_code_trace( ).
                child->local_only = abap_true.
                DATA(res) = child->trace( input = req flow = abap_true ).
                IF res-status = 'OK' AND res-physical_include IS NOT INITIAL AND res-events IS NOT INITIAL
                  AND res-scope_type <> 'FRAGMENT' AND ( options-package_name IS INITIAL OR res-package_name = options-package_name )
                  AND ( kind <> 'FORM' OR ( res-source_sha256 = digest AND res-first_line = req-anchor_line
                    AND res-scope_type = 'FORM' AND res-scope_name = obj AND res-physical_include = req-object_name ) ).
                  hop-target_type = kind. hop-target_name = obj. hop-status = 'STATIC_REFERENCE'.
                  hop-physical_include = res-physical_include. hop-package_name = res-package_name.
                  hop-first_line = res-first_line. hop-last_line = res-last_line.
                  hop-first_reference = res-events[ 1 ]. hop-direct_mentions = res-match_count.
                  child->callee_writes( EXPORTING direction = b-direction CHANGING hop = hop ).
                ENDIF.
              CATCH cx_root.
                hop-status = 'TARGET_UNVERIFIED'.
            ENDTRY.
            INSERT VALUE #( obj = key formal = b-formal direction = b-direction snapshot = hop ) INTO TABLE cache.
          ENDIF.
          IF b-direction <> 'EXPORTING'. hop-after_call = next_observation( pos ). ENDIF.
        ENDIF.
      ENDIF.
      " 入口存活指被调形参。按值输出的初始值不等于调用前的实参旧值。
      IF hop-status = 'STATIC_REFERENCE' AND hop-target_type = 'FUNC'.
        READ TABLE answer-interfaces WITH KEY call_line = b-call_line call_col = b-call_col ASSIGNING FIELD-SYMBOL(<contract>).
        IF sy-subrc = 0.
          READ TABLE <contract>-checks WITH KEY formal = b-formal actual = b-actual ASSIGNING FIELD-SYMBOL(<binding>).
          IF sy-subrc = 0.
            hop-formal_entry = COND #( WHEN <binding>-passing = 'REFERENCE' THEN 'ACTUAL_REFERENCE'
              WHEN <binding>-passing <> 'VALUE' THEN 'UNKNOWN'
              WHEN <binding>-declared = 'E' THEN 'INITIAL_NOT_CALLER_OLD' ELSE 'ACTUAL_COPY' ).
            IF <binding>-output_alias = abap_true.
              hop-writeback = 'MULTIPLE_OUTPUTS_UNVERIFIED'. hop-partial = abap_true.
            ELSEIF hop-formal_entry = 'INITIAL_NOT_CALLER_OLD' AND hop-entry_may_survive = abap_true.
              hop-writeback = 'INITIAL_OR_WRITE_ON_NORMAL_RETURN'.
            ENDIF.
          ENDIF.
        ENDIF.
      ENDIF.
      IF hop-status <> 'STATIC_REFERENCE'. state_gap( 'CALL_TARGET_PARTIAL' ). hop-partial = abap_true.
      ELSEIF hop-partial = abap_true. state_gap( 'CALLEE_FACTS_PARTIAL' ). ENDIF.
      " cache 只复用被调过程内部的证据。每个调用在调用方单独关联，绝不复用另一处的编号。
      IF hop-status <> 'INTERFACE_CONFLICT' AND pos > 0 AND line_exists( entry_calls[ table_line = pos ] ) AND clean( b-actual ) = answer-symbol
        AND b-transfer <> 'TO_CALLEE' AND NOT <site>-shared_row = abap_true.
        hop-entry_origin_id = pos.
      ENDIF.
      APPEND hop TO answer-hops.
    ENDLOOP.
  ENDMETHOD.

  METHOD state_gap.
    answer-states_partial = abap_true.
    partial( reason ).
  ENDMETHOD.

  METHOD add_values.
    " 限制每个程序点的候选集。超过容量时保留不完整标志，不把留下的写点当作唯一来源。
    IF incoming-gap = abap_true. bag-gap = abap_true. ENDIF.
    LOOP AT incoming-ids INTO DATA(idx).
      IF line_exists( bag-ids[ table_line = idx ] ). CONTINUE. ENDIF.
      IF lines( bag-ids ) >= 12.
        bag-gap = abap_true.
        " 同一分支有很多可能回传时，保留最近写点和未知入口，较早项标省略。
        IF idx <= bag-ids[ 2 ]. CONTINUE. ENDIF.
        DELETE bag-ids INDEX 2.
      ENDIF.
      INSERT idx INTO TABLE bag-ids.
    ENDLOOP.
  ENDMETHOD.

  METHOD is_alias.
    CHECK aliases IS NOT INITIAL AND operand CP '<*>*'.
    FIND FIRST OCCURRENCE OF '>' IN operand MATCH OFFSET DATA(last).
    CHECK sy-subrc = 0.
    ADD 1 TO last.
    DATA(base) = operand(last).
    found = boolc( line_exists( aliases[ table_line = base ] ) ).
  ENDMETHOD.

  METHOD apply_state.
    " 只计算当前查询符号及系统返回码。这里区分必然覆盖与可能保留旧值，不计算业务值。
    ASSIGN steps[ pos ] TO FIELD-SYMBOL(<s>).
    DATA(w) = <s>-words.
    DATA(op) = w[ 1 ].
    DATA(kind) = <s>-event-kind.
    DATA(dst) = <s>-dst.
    DATA exact TYPE abap_bool.
    DATA maybe TYPE abap_bool.
    DATA rc_set TYPE abap_bool.
    DATA rc_open TYPE abap_bool.
    DATA(name) = answer-symbol.
    DATA(watch_rc) = CONV abap_bool( boolc( name = 'SY-SUBRC' OR name = 'SYST-SUBRC' ) ).
    IF kind <> 'WRITE' AND ( <s>-src = 'SY-SUBRC' OR <s>-src = 'SYST-SUBRC' ). <s>-copy_rc = abap_true. ENDIF.
    CASE kind.
      WHEN 'READ_TABLE' OR 'AUTHORITY-CHECK' OR 'EXCEPTION_STATUS' OR 'CONCATENATE'.
        rc_set = abap_true.
      WHEN 'DB_READ'.
        IF op = 'FETCH' OR line_exists( w[ table_line = 'SINGLE' ] ) OR line_exists( w[ table_line = 'TABLE' ] ).
          rc_set = abap_true.
        ELSE. rc_open = abap_true. ENDIF.
      WHEN 'CALL'.
        IF op = 'CALL' AND line_exists( w[ table_line = 'EXCEPTIONS' ] ).
          rc_set = abap_true.
        ELSE. rc_open = abap_true. ENDIF.
      WHEN 'INSERT' OR 'MODIFY' OR 'DELETE' OR 'UPDATE' OR 'IMPORT' OR 'REFERENCE' OR 'READ'
        OR 'LOOP' OR 'ALIAS' OR 'SPECIAL_CALL' OR 'DEFERRED_CALL' OR 'INCLUDE' OR 'COMMIT' OR 'ROLLBACK'.
        rc_open = abap_true.
    ENDCASE.
    IF dst = 'SY-SUBRC' OR dst = 'SYST-SUBRC'.
      CASE kind.
        WHEN 'ASSIGNMENT' OR 'MOVE' OR 'RESET' OR 'MESSAGE'. rc_set = abap_true.
        WHEN OTHERS. rc_open = abap_true.
      ENDCASE.
    ENDIF.
    IF kind = 'ASSIGNMENT' OR kind = 'BRANCH' OR kind = 'CHECK_FALSE'.
      LOOP AT w INTO DATA(word).
        IF word CP '*(' AND word <> '(' AND word NP 'DATA(*)'. rc_open = abap_true. EXIT. ENDIF.
      ENDLOOP.
    ENDIF.
    IF rc_set = abap_true.
      <s>-rc_kind = 'RETURN_CODE_SET'.
      CLEAR current_path-rc.
      INSERT pos INTO TABLE current_path-rc-ids.
    ELSEIF rc_open = abap_true.
      <s>-rc_kind = 'RETURN_CODE_MAY_CHANGE'.
      add_values( EXPORTING incoming = VALUE #( ids = VALUE #( ( pos ) ) gap = abap_true ) CHANGING bag = current_path-rc ).
    ENDIF.
    IF watch_rc = abap_true.
      <s>-write_kind = <s>-rc_kind.
      current_path-vals = current_path-rc. <s>-out_values = current_path-vals. RETURN.
    ENDIF.
    IF ( op = 'UNASSIGN' OR kind = 'ALIAS' ) AND <s>-event-guards IS INITIAL AND dst IS NOT INITIAL.
      DELETE TABLE aliases WITH TABLE KEY table_line = dst.
    ENDIF.
    IF kind = 'ALIAS' AND ( refers( token = <s>-src symbol = name ) = abap_true OR <s>-dynamic = abap_true
      OR is_alias( <s>-src ) = abap_true ).
      IF dst IS NOT INITIAL. INSERT dst INTO TABLE aliases. ENDIF.
      IF <s>-dynamic = abap_true. current_path-vals-gap = abap_true. state_gap( 'ALIAS_WRITE_UNVERIFIED' ). ENDIF.
    ENDIF.
    " 部分赋值保留未覆盖区域的原来源，区分纯变量和带偏移的写目标。
    DATA(prefix_len) = strlen( name ).
    IF strlen( dst ) > prefix_len AND dst(prefix_len) = name AND ( dst+prefix_len(1) = '+' OR dst+prefix_len(1) = '(' ).
      maybe = abap_true. <s>-write_kind = 'PARTIAL_UPDATE'.
    ELSEIF kind = 'CALL' OR kind = 'DEFERRED_CALL' OR kind = 'SPECIAL_CALL'.
      DATA section TYPE string.
      " 简写的方法调用省略 EXPORTING 时，顶层具名入参不作为显式回写。
      IF op CP '*(' AND <s>-dynamic IS INITIAL. section = 'EXPORTING'. ENDIF.
      LOOP AT w INTO DATA(token) FROM 2.
        DATA(index) = sy-tabix.
        IF token = 'EXCEPTIONS'. EXIT. ENDIF.
        IF token = 'EXPORTING' OR token = 'IMPORTING' OR token = 'CHANGING' OR token = 'TABLES'
          OR token = 'USING' OR token = 'RECEIVING'. section = token. CONTINUE. ENDIF.
        IF op <> 'PERFORM' AND part( words = w pos = index + 1 ) = '='. CONTINUE. ENDIF.
        DATA(actual) = clean( token ).
        DATA(indirect) = is_alias( actual ).
        CHECK indirect = abap_true OR refers( token = actual symbol = name ) = abap_true.
        IF kind <> 'CALL'.
          current_path-vals-gap = abap_true. EXIT.
        ENDIF.
        IF section = 'EXPORTING' AND <s>-dynamic IS INITIAL.
          IF token CP '*(' OR ( index > 2 AND w[ index - 1 ] <> '=' AND op CP '*(' ).
            current_path-vals-gap = abap_true.
          ENDIF.
          CONTINUE.
        ENDIF.
        " 别名实参可以回写，但不借此伪造原变量和形参的直接绑定。
        maybe = abap_true.
        <s>-write_kind = COND #( WHEN indirect = abap_true THEN 'POSSIBLE_ALIAS_WRITE' ELSE 'POSSIBLE_WRITEBACK' ).
        EXIT.
      ENDLOOP.
      " 内部子例程还可通过全局变量产生影响。没有形参关系时只保留缺口，不造一个回写点。
      IF op = 'PERFORM' AND maybe IS INITIAL AND kind = 'CALL'.
        current_path-vals-gap = abap_true.
      ENDIF.
    ELSEIF kind = 'REFERENCE'.
      CASE op.
        WHEN 'ADD'. dst = after( words = w marker = 'TO' ).
        WHEN 'SUBTRACT'. dst = after( words = w marker = 'FROM' ).
        WHEN 'MULTIPLY' OR 'DIVIDE'. dst = part( words = w pos = 2 ).
      ENDCASE.
      IF dst = name. exact = abap_true. <s>-write_kind = 'UPDATE_FROM_PREVIOUS'.
      ELSEIF is_alias( dst ) = abap_true.
        maybe = abap_true. <s>-write_kind = 'POSSIBLE_ALIAS_WRITE'.
      ELSE.
        " 未识别语句可能改写原变量或已知别名。缺少方向时不能断言旧值唯一。
        LOOP AT w INTO DATA(operand) FROM 2.
          DATA(value_operand) = clean( operand ).
          IF refers( token = value_operand symbol = name ) = abap_true OR is_alias( value_operand ) = abap_true.
            current_path-vals-gap = abap_true. EXIT.
          ENDIF.
        ENDLOOP.
      ENDIF.
    ELSEIF dst = name AND op <> 'UNASSIGN'.
      CASE kind.
        WHEN 'ASSIGNMENT' OR 'MOVE'.
          exact = abap_true.
          <s>-write_kind = COND #( WHEN <s>-copy_rc = abap_true THEN 'COPY_RETURN_CODE'
            WHEN <s>-src = name THEN 'UPDATE_FROM_PREVIOUS' ELSE 'ASSIGN' ).
          IF kind = 'ASSIGNMENT'.
            LOOP AT w INTO DATA(rhs) FROM 3.
              IF rhs = name. <s>-write_kind = 'UPDATE_FROM_PREVIOUS'. EXIT. ENDIF.
            ENDLOOP.
          ENDIF.
        WHEN 'RESET'.
          exact = abap_true. <s>-write_kind = 'RESET'.
        WHEN 'MESSAGE'.
          exact = abap_true. <s>-write_kind = 'FORMAT_INTO'.
        WHEN 'WRITE' OR 'CONDENSE' OR 'CONCATENATE'.
          exact = abap_true.
          <s>-write_kind = COND #( WHEN <s>-uses_previous = abap_true THEN 'UPDATE_FROM_PREVIOUS' ELSE <s>-event-effect ).
        WHEN 'READ_TABLE' OR 'DB_READ' OR 'LOOP'.
          maybe = abap_true. <s>-write_kind = 'CONDITIONAL_WRITE'.
        WHEN OTHERS.
          maybe = abap_true. <s>-write_kind = 'PARTIAL_UPDATE'.
      ENDCASE.
    ELSEIF dst IS NOT INITIAL AND op <> 'UNASSIGN' AND kind <> 'ALIAS'.
      IF is_alias( dst ) = abap_true.
        " 仅对相邻、无分支、无转换的直接绑定认定写入源对象。其他别名保留不确定性。
        IF pos > 1 AND kind = 'ASSIGNMENT' AND <s>-event-guards IS INITIAL AND name NS '<' AND name NS '->'
          AND steps[ pos - 1 ]-event-kind = 'ALIAS' AND steps[ pos - 1 ]-src = name AND steps[ pos - 1 ]-dst = dst
          AND steps[ pos - 1 ]-event-guards IS INITIAL AND lines( steps[ pos - 1 ]-words ) = 4
          AND steps[ pos - 1 ]-token_from + 4 = <s>-token_from.
          exact = abap_true. <s>-write_kind = 'DIRECT_ALIAS_WRITE'.
        ELSE.
          maybe = abap_true. <s>-write_kind = 'POSSIBLE_ALIAS_WRITE'.
        ENDIF.
      ELSEIF refers( token = dst symbol = name ) = abap_true.
        DATA(len) = strlen( dst ).
        IF ( kind = 'ASSIGNMENT' OR kind = 'MOVE' OR kind = 'RESET' ) AND strlen( name ) > len + 1
          AND name+len(1) = '-' AND name NS '->' AND name NS '=>'.
          exact = abap_true. <s>-write_kind = 'WHOLE_STRUCTURE_WRITE'.
        ELSE.
          maybe = abap_true. <s>-write_kind = 'PARTIAL_UPDATE'.
        ENDIF.
      ENDIF.
    ENDIF.
    " 清空显式表体不等于清空同名表头，反方向也不能直接替代。
    DATA(body) = name && '[]'.
    IF exact = abap_true AND ( ( options-symbol CS '[]' AND NOT line_exists( w[ table_line = options-symbol ] ) AND op <> 'REFRESH' )
      OR ( options-symbol NS '[]' AND ( line_exists( w[ table_line = body ] ) OR op = 'REFRESH' ) ) ).
      CLEAR exact. maybe = abap_true. <s>-write_kind = 'HEADER_OR_BODY_UNKNOWN'.
      state_gap( 'TABLE_HEADER_OR_BODY_UNVERIFIED' ).
    ENDIF.
    IF exact = abap_true.
      CLEAR current_path-vals.
      INSERT pos INTO TABLE current_path-vals-ids.
      IF <s>-uses_previous = abap_true. current_path-vals-gap = <s>-route-vals-gap. ENDIF.
      IF name CS '<' OR name CS '->'. current_path-vals-gap = abap_true. ENDIF.
    ELSEIF maybe = abap_true.
      add_values( EXPORTING incoming = VALUE #( ids = VALUE #( ( pos ) ) gap = abap_true ) CHANGING bag = current_path-vals ).
    ENDIF.
    IF exact = abap_true OR maybe = abap_true OR kind = 'CALL' OR kind = 'SPECIAL_CALL'
      OR kind = 'DEFERRED_CALL' OR kind = 'REFERENCE' OR kind = 'ALIAS'.
      CLEAR: current_path-produced, current_path-outcome, current_path-rc_line.
    ENDIF.
    IF maybe = abap_true AND <s>-shared_row IS INITIAL AND name NS '<' AND name NS '->' AND options-symbol NS '[]'.
      IF kind = 'READ_TABLE' AND ( <s>-event-effect = 'READ_ROW_ON_HIT' OR <s>-event-effect = 'READ_FIELDS_ON_HIT' )
        AND ( dst = name OR ( strlen( name ) > strlen( dst ) AND refers( token = dst symbol = name ) = abap_true ) ).
        current_path-produced = pos.
      ELSEIF <s>-write_kind = 'POSSIBLE_WRITEBACK' AND op = 'CALL' AND w[ 2 ] = 'FUNCTION' AND <s>-dynamic IS INITIAL.
        current_path-produced = pos.
        IF NOT line_exists( w[ table_line = 'EXCEPTIONS' ] ). current_path-outcome = 1. ENDIF.
      ENDIF.
    ENDIF.
    <s>-out_values = current_path-vals.
  ENDMETHOD.

  METHOD expose_origin.
    CHECK idx > 0 AND NOT line_exists( answer-origins[ id = idx ] ).
    IF lines( answer-origins ) >= 64. state_gap( 'ORIGINS_PAGE_LIMIT' ). RETURN. ENDIF.
    ASSIGN steps[ idx ] TO FIELD-SYMBOL(<s>).
    CHECK sy-subrc = 0.
    INSERT VALUE #( id = idx line = <s>-event-line col = <s>-event-col path_id = expose_path( <s>-route )
      action = COND #( WHEN <s>-write_kind IS INITIAL THEN <s>-rc_kind ELSE <s>-write_kind )
      statement = <s>-event-statement ) INTO TABLE answer-origins.
  ENDMETHOD.

  METHOD expose_state.
    CHECK NOT line_exists( answer-states[ line = steps[ pos ]-event-line col = steps[ pos ]-event-col ] ).
    IF lines( answer-states ) >= 25. state_gap( 'STATE_PAGE_LIMIT' ). RETURN. ENDIF.
    ASSIGN steps[ pos ] TO FIELD-SYMBOL(<s>).
    DATA(path_id) = expose_path( <s>-route ).
    DATA(mark) = VALUE ty_state( line = <s>-event-line col = <s>-event-col path_id = path_id
      action = COND #( WHEN <s>-write_kind IS INITIAL THEN 'OBSERVE' ELSE <s>-write_kind )
      incoming = <s>-route-vals-ids outgoing = <s>-out_values-ids at_target = at_target ).
    IF <s>-route-vals-gap = abap_true OR <s>-out_values-gap = abap_true OR <s>-route-uncertain = abap_true
      OR answer-paths[ path_id ]-reachability <> 'STATIC_POSSIBLE' OR answer-paths[ path_id ]-partial = abap_true.
      mark-incomplete = abap_true.
    ENDIF.
    IF <s>-copy_rc = abap_true.
      mark-copied_rc_from = <s>-route-rc-ids.
      IF <s>-route-rc-gap = abap_true. mark-incomplete = abap_true. ENDIF.
    ENDIF.
    LOOP AT mark-incoming INTO DATA(idx). expose_origin( idx ). ENDLOOP.
    LOOP AT mark-outgoing INTO idx. expose_origin( idx ). ENDLOOP.
    LOOP AT mark-copied_rc_from INTO idx. expose_origin( idx ). ENDLOOP.
    IF mark-incomplete = abap_true AND ( lines( mark-incoming ) >= 12 OR lines( mark-outgoing ) >= 12
      OR lines( mark-copied_rc_from ) >= 12 ). state_gap( 'VALUE_ORIGINS_LIMIT' ). ENDIF.
    IF answer-states_partial = abap_true. mark-incomplete = abap_true. ENDIF.
    APPEND mark TO answer-states.
    IF <s>-route-produced > 0. observe_input( pos = pos mark = mark ). ENDIF.
  ENDMETHOD.

  METHOD partial.
    answer-facts_partial = abap_true. issue( reason ).
  ENDMETHOD.

  METHOD record_context.
    " 单独列出本页条件，ELSE / WHEN 同时携带外层开启点。坐标均来自同一份扫描。
    CHECK guards IS NOT INITIAL.
    DATA parts TYPE string_table.
    DATA(key) = guards.
    REPLACE ALL OCCURRENCES OF '>' IN key WITH '/'.
    SPLIT key AT '/' INTO TABLE parts.
    LOOP AT parts INTO DATA(segment).
      DATA(id) = condense( segment ).
      CHECK NOT line_exists( answer-guard_sites[ id = id ] ).
      IF lines( answer-guard_sites ) >= 48. partial( 'GUARD_SITES_PARTIAL' ). EXIT. ENDIF.
      READ TABLE conditions WITH TABLE KEY id = id INTO DATA(item).
      IF sy-subrc = 0.
        INSERT item INTO TABLE answer-guard_sites.
      ELSE. partial( 'GUARD_SITE_UNAVAILABLE' ). ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD site.
    " 只给已有语句定位。注册并不证明回调执行，发出事件也不能证明收件人。
    CHECK lines( w ) >= 2 AND w[ 2 ] <> '=' AND w[ 2 ] <> '?='.
    CASE w[ 1 ].
      WHEN 'SET'.
        IF w[ 2 ] = 'HANDLER' AND lines( w ) >= 3.
          item-action = 'REGISTER_HANDLER'. DATA(extent) = lines( w ).
          DATA(act) = line_index( w[ table_line = 'ACTIVATION' ] ).
          IF act >= 4 AND act < extent.
            item-activation = w[ act + 1 ]. extent = act - 1.
            CASE item-activation.
              WHEN 'ABAP_FALSE' OR 'SPACE'. item-action = 'DEREGISTER_HANDLER'.
              WHEN 'ABAP_TRUE'.
              WHEN OTHERS. item-action = 'HANDLER_BY_ACTIVATION'.
            ENDCASE.
          ENDIF.
          DATA(at_for) = line_index( w[ table_line = 'FOR' ] ).
          IF at_for >= 4 AND at_for < extent.
            item-sender = w[ at_for + 1 ].
            IF item-sender = 'ALL' AND part( words = w pos = at_for + 2 ) = 'INSTANCES'.
              item-sender = 'ALL INSTANCES'.
            ENDIF.
            extent = at_for - 1.
          ENDIF.
          LOOP AT w INTO DATA(handler) FROM 3 TO extent.
            item-operand = condense( |{ item-operand } { handler }| ).
            IF strlen( item-operand ) > 160. item-operand = 'MULTIPLE_SEE_SOURCE'. EXIT. ENDIF.
          ENDLOOP.
        ELSEIF w[ 2 ] = 'PF-STATUS' AND lines( w ) >= 3.
          item-action = 'GUI_STATUS_SELECTION'. item-operand = w[ 3 ].
        ELSEIF w[ 2 ] = 'SCREEN' AND lines( w ) >= 3.
          item-action = 'SET_NEXT_SCREEN'. item-operand = w[ 3 ].
        ENDIF.
      WHEN 'RAISE'.
        IF w[ 2 ] = 'EVENT' AND lines( w ) >= 3.
          item-action = 'RAISE_EVENT'. item-operand = w[ 3 ].
        ELSEIF w[ 2 ] <> 'RESUMABLE' AND w[ 2 ] <> 'SHORTDUMP'.
          item-action = 'EXCEPTION_NO_NORMAL_FALLTHROUGH'. item-operand = w[ 2 ].
        ENDIF.
      WHEN 'MESSAGE'.
        DATA(n) = lines( w ).
        IF n >= 4 AND w[ n - 1 ] = 'RAISING' AND w[ n - 2 ] <> 'WITH'.
          item-action = 'MESSAGE_RAISING_CHECK_CALLER'. item-operand = w[ n ].
        ENDIF.
      WHEN 'CALL'.
        CHECK lines( w ) >= 3.
        CASE w[ 2 ].
          WHEN 'SCREEN' OR 'SUBSCREEN' OR 'BADI' OR 'CUSTOMER-FUNCTION'.
            item-action = |CALL_{ w[ 2 ] }|. item-operand = w[ 3 ].
        ENDCASE.
    ENDCASE.
  ENDMETHOD.

  METHOD scan_page.
    CHECK page-success = abap_true
      AND page-start_line = 1 AND page-returned_lines = page-total_lines AND page-end_line = page-total_lines
      AND page-physical_include IS NOT INITIAL AND page-source_sha256 IS NOT INITIAL
      AND page-physical_start_line > 0 AND page-physical_end_line - page-physical_start_line + 1 = page-returned_lines
      AND page-returned_lines BETWEEN 1 AND 600 AND strlen( page-source ) <= 72000.
    DATA source TYPE string_table.
    SPLIT page-source AT cl_abap_char_utilities=>newline INTO TABLE source.
    CHECK lines( source ) = page-returned_lines.
    LOOP AT source ASSIGNING FIELD-SYMBOL(<row>).
      DATA(prefix) = |{ sy-tabix } \| |.
      DATA(len) = strlen( prefix ).
      IF strlen( <row> ) < len OR <row>(len) <> prefix. RETURN. ENDIF.
      <row> = <row>+len.
    ENDLOOP.
    SCAN ABAP-SOURCE source TOKENS INTO unit-tokens STATEMENTS INTO unit-statements WITHOUT TRMAC.
    IF sy-subrc <> 0 OR lines( unit-tokens ) > 12000 OR lines( unit-statements ) < 2. CLEAR unit. ENDIF.
  ENDMETHOD.

  METHOD local_site.
    DATA(found) = local_sites( page = page targets = VALUE #( ( callee ) ) ).
    IF found IS NOT INITIAL. row = found[ 1 ]-physical_line. ENDIF.
  ENDMETHOD.

  METHOD local_sites.
    " 每个完整授权页只扫描一次。仍检查页尾的宏和不支持语法，各目标只取第一次命中。
    " 只读已获准的完整活动页。仅返回物理坐标，未命中不能推出不存在调用。
    CHECK ( page-object_type = 'PROG' OR page-object_type = 'FUNC' OR page-object_type = 'INCL' )
      AND targets IS NOT INITIAL AND page-range_complete = abap_true AND page-truncated IS INITIAL.
    DATA(unit) = scan_page( page ).
    DATA(parser) = NEW zcl_ai_code_trace( ).
    DATA words TYPE string_table.
    LOOP AT unit-statements INTO DATA(st).
      " SCAN 对空语句可返回零个词。跳过合法空区间，其余无效范围仍拒绝整页。
      IF st-from > 0 AND st-to = st-from - 1 AND st-to <= lines( unit-tokens ). CONTINUE. ENDIF.
      IF st-from < 1 OR st-to < st-from OR st-to > lines( unit-tokens ). CLEAR found. RETURN. ENDIF.
      DATA(op) = unit-tokens[ st-from ].
      IF op-str = 'DEFINE' OR op-str = 'EXEC' OR op-str = 'TEST-SEAM' OR op-str = 'TEST-INJECTION'.
        CLEAR found. RETURN.
      ENDIF.
      IF op-str = 'CLASS'.
        LOOP AT unit-tokens TRANSPORTING NO FIELDS FROM st-from TO st-to WHERE str = 'TESTING'.
          CLEAR found. RETURN.
        ENDLOOP.
      ENDIF.
      CHECK op-str = 'CALL' AND st-to >= st-from + 2 AND unit-tokens[ st-from + 1 ]-str = 'FUNCTION'.
      CLEAR words.
      DATA(last) = nmin( val1 = st-from + 3 val2 = st-to ).
      LOOP AT unit-tokens INTO DATA(token) FROM st-from TO last.
        APPEND token-str TO words.
      ENDLOOP.
      DATA(dest) = to_upper( parser->static_target( words ) ).
      IF dest IS NOT INITIAL AND line_exists( targets[ table_line = dest ] ) AND NOT line_exists( found[ operand = dest ] ).
        APPEND VALUE #( physical_line = page-physical_start_line + op-row - 1 col = op-col + 1 operand = dest ) TO found.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD source_index.
    CHECK page-object_type = 'METH' OR page-object_type = 'FUNC'.
    DATA(unit) = scan_page( page ).
    CHECK unit-statements IS NOT INITIAL.
    DATA(tokens) = unit-tokens.
    DATA(st) = unit-statements.
    DATA(parser) = NEW zcl_ai_code_trace( ).
    DATA: w TYPE string_table, previous TYPE string_table, prev_line TYPE i.
    " 只读页内绑定。绝不由单元入口隐式读取被调对象。原定位点优先占用原有 16 项限额。
    DATA receivers TYPE ty_sites.
    parser->doc-tokens = tokens.
    LOOP AT st INTO DATA(s).
      IF s-from < 1 OR s-to < s-from OR s-to > lines( tokens ). CLEAR result. RETURN. ENDIF.
      CLEAR w.
      LOOP AT tokens ASSIGNING FIELD-SYMBOL(<token>) FROM s-from TO s-to.
        APPEND <token>-str TO w.
      ENDLOOP.
      IF w[ 1 ] = 'EXEC' OR w[ 1 ] = 'DEFINE' OR w[ 1 ] = 'TEST-SEAM' OR w[ 1 ] = 'TEST-INJECTION'.
        CLEAR result. RETURN.
      ENDIF.
      DATA(item) = parser->site( w ).
      IF lines( w ) >= 7 AND w[ 1 ] = 'CALL' AND w[ 2 ] = 'FUNCTION' AND parser->static_target( w ) IS NOT INITIAL.
        DATA(at_call) = tokens[ s-from ].
        CLEAR parser->answer-bindings.
        parser->binding_map( VALUE #( token_from = s-from words = w
          event = VALUE #( line = at_call-row col = at_call-col + 1 ) ) ).
        LOOP AT parser->answer-bindings INTO DATA(receiver) WHERE direction <> 'EXPORTING'.
          IF lines( receivers ) >= 16. result-truncated = abap_true. EXIT. ENDIF.
          DATA(expr) = |{ receiver-call_name } { receiver-direction } { receiver-formal } = { receiver-actual }|.
          IF strlen( expr ) > 160. result-truncated = abap_true. CONTINUE. ENDIF.
          APPEND VALUE #( physical_line = page-physical_start_line + receiver-line - 1 col = receiver-col
            action = 'FUNCTION_BINDING_ONLY_RETURN_UNVERIFIED' operand = expr
            prior_call_line = page-physical_start_line + at_call-row - 1 ) TO receivers.
        ENDLOOP.
      ENDIF.
      " 只连词法上紧邻的显式实参。无子过程证据时保留可能性，不能宣称已改值。
      IF w[ 1 ] = 'CHECK' AND lines( w ) >= 3 AND w[ 2 ] <> '=' AND w[ 2 ] <> '?='
        AND w[ 2 ] <> 'NOT' AND w[ 2 ] NS '(' AND w[ 2 ] NS ')'.
        item-action = 'CHECK_CURRENT_VALUE'. item-operand = w[ 2 ].
        IF lines( previous ) >= 4 AND previous[ 1 ] = 'PERFORM'.
          DATA(change) = line_index( previous[ table_line = 'CHANGING' ] ).
          IF change >= 3.
            LOOP AT previous INTO DATA(actual) FROM change.
              IF actual = w[ 2 ].
                item-prior_call_line = prev_line. item-action = 'CHECK_AFTER_POSSIBLE_WRITE'. EXIT.
              ENDIF.
            ENDLOOP.
          ENDIF.
        ENDIF.
      ENDIF.
      previous = w. prev_line = page-physical_start_line + tokens[ s-from ]-row - 1.
      CHECK item-action IS NOT INITIAL.
      IF lines( result-sites ) >= 16. result-truncated = abap_true. EXIT. ENDIF.
      item-physical_line = prev_line. item-col = tokens[ s-from ]-col + 1.
      APPEND item TO result-sites.
    ENDLOOP.
    LOOP AT receivers INTO item.
      IF lines( result-sites ) >= 16. result-truncated = abap_true. EXIT. ENDIF.
      APPEND item TO result-sites.
    ENDLOOP.
    IF result-sites IS NOT INITIAL. result-basis = 'STATIC_SITES_ONLY_NOT_RUNTIME_OR_NORMAL_RETURN'. ENDIF.
  ENDMETHOD.

  METHOD facts.
    " 词法事实与推测的值传播分开。只记录能判定的直接操作，不把前一步赋值当成唯一写入分量。
    ASSIGN step-event TO FIELD-SYMBOL(<e>).
    DATA(w) = step-words.
    DATA(link) = site( w ).
    IF link-action IS NOT INITIAL AND link-action <> 'EXCEPTION_NO_NORMAL_FALLTHROUGH'.
      <e>-effect = link-action. <e>-source_operand = link-sender. <e>-target_operand = link-operand.
      IF link-activation IS NOT INITIAL. <e>-relation = |ACTIVATION { link-activation }|. ENDIF.
    ENDIF.
    CASE <e>-kind.
      WHEN 'CHECK_FALSE'.
        IF line_exists( frames[ loop = abap_true ] ). <e>-effect = 'NEXT_ITERATION_IF_FALSE'.
        ELSEIF block-kind <> 'FRAGMENT' AND block-kind <> 'EVENT' AND block-kind IS NOT INITIAL
          AND NOT line_exists( answer-issues[ table_line = 'UNBALANCED_CONTROL_CONTEXT' ] ).
          <e>-effect = 'LEAVE_PROCEDURE_IF_FALSE'.
        ELSE. <e>-effect = 'LEAVE_BLOCK_IF_FALSE'. ENDIF.
      WHEN 'READ_TABLE'.
        <e>-source_operand = step-src.
        DATA(at_transport) = line_index( w[ table_line = 'TRANSPORTING' ] ).
        IF at_transport > 0 AND part( words = w pos = at_transport + 1 ) = 'NO'
          AND part( words = w pos = at_transport + 2 ) = 'FIELDS'.
          <e>-effect = 'EXISTENCE_ONLY'. CLEAR step-dst.
        ELSEIF line_exists( w[ table_line = 'INTO' ] ) AND
          part( words = w pos = line_index( w[ table_line = 'INTO' ] ) - 1 ) = 'REFERENCE'.
          <e>-effect = 'REFERENCE_ON_HIT'.
        ELSEIF line_exists( w[ table_line = 'INTO' ] ).
          <e>-effect = COND #( WHEN line_exists( w[ table_line = 'TRANSPORTING' ] ) THEN 'READ_FIELDS_ON_HIT' ELSE 'READ_ROW_ON_HIT' ).
        ELSEIF line_exists( w[ table_line = 'ASSIGNING' ] ) AND step-dst CP '<*>'.
          <e>-effect = 'ALIAS_ON_HIT'.
        ENDIF.
        <e>-target_operand = step-dst.
      WHEN 'INSERT' OR 'APPEND'.
        CHECK <e>-kind = 'APPEND' OR line_exists( w[ table_line = 'INTO' ] ).
        CHECK step-dst IS NOT INITIAL AND step-src IS NOT INITIAL.
        CHECK w[ 2 ] <> 'REPORT' AND w[ 2 ] <> 'INTO' AND w[ 2 ] <> 'VALUE' AND w[ 2 ] <> 'CORRESPONDING'.
        CHECK w[ 2 ] = 'LINES' OR ( <e>-kind = 'INSERT' AND part( words = w pos = 3 ) = 'INTO' )
          OR ( <e>-kind = 'APPEND' AND part( words = w pos = 3 ) = 'TO' ).
        <e>-effect = COND #( WHEN w[ 2 ] = 'LINES' THEN 'ADD_LINES' ELSE 'ADD_ROW_FROM_OPERAND' ).
        <e>-source_operand = step-src. <e>-target_operand = step-dst.
      WHEN 'MOVE' OR 'ASSIGNMENT' OR 'MOVE-CORRESPONDING' OR 'LOOP' OR 'DB_READ' OR 'RESET'.
        <e>-source_operand = step-src. <e>-target_operand = step-dst.
        IF <e>-kind = 'LOOP'. <e>-effect = 'ITERATE_SOURCE'.
        ELSEIF <e>-kind = 'MOVE-CORRESPONDING'. <e>-effect = 'MATCHING_COMPONENTS_ONLY'.
        ELSEIF w[ 1 ] = 'UNASSIGN'. <e>-effect = 'DETACH_ALIAS'.
        ELSEIF <e>-kind = 'RESET'. <e>-effect = 'RESET_TARGET'.
        ELSEIF <e>-kind = 'ASSIGNMENT' AND step-src IS INITIAL.
          <e>-effect = 'EXPRESSION_VERIFY'.
          LOOP AT w INTO DATA(term) FROM 3.
            IF term CP '*(' AND term <> '('. partial( 'EXPRESSION_BINDINGS_READ_SOURCE' ). EXIT. ENDIF.
          ENDLOOP.
        ENDIF.
      WHEN 'MESSAGE'.
        IF line_exists( w[ table_line = 'INTO' ] ). <e>-effect = 'FORMAT_INTO'. <e>-target_operand = step-dst.
        ELSEIF link-action IS INITIAL. <e>-effect = 'REQUIRES_PROCESSING_CONTEXT'. ENDIF.
      WHEN 'DEFERRED_CALL'. <e>-effect = 'REGISTERED_NOT_EXECUTED_HERE'.
      WHEN 'CONTINUE'. <e>-effect = 'NEXT_ITERATION'.
      WHEN 'EXIT_LOOP'. <e>-effect = 'LEAVE_INNERMOST_LOOP'.
      WHEN 'RETURN' OR 'EXIT_BLOCK'. <e>-effect = 'LEAVE_BLOCK'.
    ENDCASE.
  ENDMETHOD.

  METHOD binding_map.
    " CALL 语句从调用者看方向。仅收纳完整、具名、单一实参，不拆表达式或把异常映射算作传参。
    DATA(w) = step-words.
    DATA(op) = w[ 1 ].
    DATA(n) = lines( w ).
    CHECK n >= 4.
    IF step-shared_row = abap_true. partial( 'CHAIN_BINDING_READ_SOURCE' ). RETURN. ENDIF.
    DATA(first) = 4.
    DATA(dir) = CONV string( '' ).
    DATA name TYPE string.
    IF op = 'CALL' AND w[ 2 ] = 'CUSTOMER-FUNCTION'.
      " 出口编号在调用者上下文内才有意义。不能当成同名函数去解析。
      name = |{ w[ 2 ] } { w[ 3 ] }|.
    ELSEIF op = 'CALL' AND ( w[ 2 ] = 'METHOD' OR w[ 2 ] = 'FUNCTION' OR w[ 2 ] = 'BADI' ).
      name = w[ 3 ].
    ELSEIF op CP '*(' AND ( op CS '->' OR op CS '=>' OR op CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/~(' ).
      first = 2. name = op. dir = 'EXPORTING'.
    ELSE. RETURN. ENDIF.
    IF step-dynamic = abap_true. partial( 'DYNAMIC_BINDING_UNVERIFIED' ). RETURN. ENDIF.
    IF strlen( name ) > 120. partial( 'CALL_NAME_LIMIT' ). RETURN. ENDIF.
    DATA(idx) = first.
    WHILE idx <= n.
      DATA(formal) = w[ idx ].
      IF formal = ')' OR formal = 'EXCEPTIONS'. EXIT. ENDIF.
      DATA(next) = part( words = w pos = idx + 1 ).
      IF next <> '='.
        CASE formal.
          WHEN 'EXPORTING' OR 'IMPORTING' OR 'TABLES' OR 'CHANGING' OR 'RECEIVING'.
            dir = formal. ADD 1 TO idx. CONTINUE.
          WHEN 'IN' OR 'UPDATE' OR 'TASK' OR 'BACKGROUND' OR 'LOCAL'.
            IF dir IS INITIAL. ADD 1 TO idx. CONTINUE. ENDIF.
        ENDCASE.
        partial( 'COMPLEX_BINDING_READ_SOURCE' ). EXIT.
      ENDIF.
      IF dir IS INITIAL OR idx + 2 > n. partial( 'COMPLEX_BINDING_READ_SOURCE' ). EXIT. ENDIF.
      DATA(arg) = w[ idx + 2 ].
      DATA(after_arg) = part( words = w pos = idx + 3 ).
      IF arg CS '(' AND arg NP 'DATA(*)' AND arg NP 'FIELD-SYMBOL(*)'.
        partial( 'COMPLEX_BINDING_READ_SOURCE' ). EXIT.
      ENDIF.
      IF after_arg IS NOT INITIAL AND after_arg <> ')' AND after_arg <> 'EXCEPTIONS'
        AND after_arg <> 'EXPORTING' AND after_arg <> 'IMPORTING' AND after_arg <> 'TABLES'
        AND after_arg <> 'CHANGING' AND after_arg <> 'RECEIVING' AND part( words = w pos = idx + 4 ) <> '='.
        partial( 'COMPLEX_BINDING_READ_SOURCE' ). EXIT.
      ENDIF.
      FIND REGEX '^[A-Z_/][A-Z0-9_/]*$' IN formal.
      IF sy-subrc <> 0. partial( 'COMPLEX_BINDING_READ_SOURCE' ). EXIT. ENDIF.
      DATA(operand) = clean( arg ).
      FIND REGEX '^([A-Z_/][A-Z0-9_/]*|<[A-Z0-9_]+>)((->|=>|-)[A-Z0-9_/~]+)*$' IN operand.
      IF sy-subrc <> 0 OR strlen( arg ) > 120.
        partial( 'EXPRESSION_OR_LITERAL_NOT_FOLLOWED' ). ADD 3 TO idx. CONTINUE.
      ENDIF.
      " 为页面后段直接匹配的实参留位，避免前几处长签名耗尽整页。
      IF lines( answer-bindings ) >= 50. partial( 'BINDINGS_LIMIT' ). EXIT. ENDIF.
      IF lines( answer-bindings ) >= 36 AND refers( token = operand symbol = answer-symbol ) = abap_false.
        partial( 'BINDINGS_LIMIT' ). ADD 3 TO idx. CONTINUE.
      ENDIF.
      READ TABLE doc-tokens INDEX step-token_from + idx - 1 INTO DATA(tok).
      IF sy-subrc <> 0. partial( 'BINDING_POSITION_UNAVAILABLE' ). EXIT. ENDIF.
      DATA(pair) = VALUE ty_binding( call_line = step-event-line call_col = step-event-col line = tok-row col = tok-col + 1
        call_name = name direction = dir formal = formal actual = arg on_symbol = refers( token = operand symbol = answer-symbol )
        transfer = COND #( WHEN dir = 'EXPORTING' THEN 'TO_CALLEE'
                           WHEN dir = 'IMPORTING' OR dir = 'RECEIVING' THEN 'TO_CALLER' ELSE 'BIDIRECTIONAL' ) ).
      APPEND pair TO answer-bindings.
      ADD 3 TO idx.
    ENDWHILE.
  ENDMETHOD.

  METHOD compatible.
    " 每一层用开启语句的物理坐标区分。相同 IF/CASE 的不同分支不能直接相连。
    yes = abap_true.
    CHECK left IS NOT INITIAL AND right IS NOT INITIAL AND left <> right.
    DATA a TYPE string_table. DATA b TYPE string_table.
    SPLIT left AT '/' INTO TABLE a. SPLIT right AT '/' INTO TABLE b.
    LOOP AT a INTO DATA(x).
      DATA(pos) = sy-tabix.
      IF pos > lines( b ). RETURN. ENDIF.
      DATA(y) = b[ pos ].
      " 分隔符两边可能有空格。父路径的末层与嵌套路径的同层要按同一格式比较。
      CHECK condense( x ) <> condense( y ).
      DATA lx TYPE string. DATA ly TYPE string. DATA rest TYPE string.
      SPLIT x AT '>' INTO lx rest. SPLIT y AT '>' INTO ly rest.
      IF condense( lx ) = condense( ly ). yes = abap_false. ENDIF.
      RETURN.
    ENDLOOP.
  ENDMETHOD.

  METHOD follow.
    " 正向与反向各走一次。只跟随有界的候选副本，不用变量名跨过程拼接。
    DATA(count) = lines( steps ).
    DATA(base) = lines( watched ).
    DO count TIMES.
      DATA(i) = sy-index.
      IF backward = abap_true. i = count + 1 - i. ENDIF.
      READ TABLE steps INDEX i ASSIGNING FIELD-SYMBOL(<step>).
      CHECK <step>-dst IS NOT INITIAL.
      DATA(src) = <step>-src. DATA(dst) = <step>-dst.
      IF backward = abap_true. src = <step>-dst. dst = <step>-src. ENDIF.
      DATA(guards) = <step>-event-guards.
      DATA(n) = lines( watched ).
      LOOP AT watched ASSIGNING FIELD-SYMBOL(<link>) TO n.
        DATA(idx) = sy-tabix.
        CHECK idx = 1 OR idx > base.
        CHECK <link>-first <= i AND <link>-last >= i.
        CHECK compatible( left = <link>-guards right = guards ) = abap_true.
        " 派生副本的无条件覆盖或清空在此截断。条件覆盖不能作为原值延续的证明。
        IF idx > 1 AND <link>-name = <step>-dst AND <step>-src <> <step>-dst
          AND ( <step>-event-kind = 'RESET' OR <step>-event-kind = 'MOVE'
          OR <step>-event-kind = 'ASSIGNMENT' OR <step>-event-kind = 'ALIAS'
          OR ( ( <step>-event-kind = 'WRITE' OR <step>-event-kind = 'CONCATENATE' ) AND <step>-uses_previous = abap_false ) ).
          IF backward = abap_true. <link>-first = i. ELSE. <link>-last = i. ENDIF.
          IF guards IS NOT INITIAL AND guards <> <link>-guards. issue( 'CONDITIONAL_REBIND_VERIFY' ). ENDIF.
        ENDIF.
        CHECK <step>-dynamic IS INITIAL AND src IS NOT INITIAL AND dst IS NOT INITIAL AND src <> dst.
        DATA(target) = dst.
        IF src <> <link>-name.
          DATA(size) = strlen( src ).
          CHECK strlen( <link>-name ) > size AND <link>-name(size) = src AND <link>-name+size(1) = '-'.
          CHECK <step>-event-kind = 'MOVE-CORRESPONDING' OR <step>-event-kind = 'ASSIGNMENT'
             OR <step>-event-kind = 'MOVE' OR <step>-event-kind = 'READ_TABLE' OR <step>-event-kind = 'LOOP'.
          target = dst && <link>-name+size.
          issue( 'COMPONENT_MAPPING_UNVERIFIED' ).
        ENDIF.
        CHECK target <> answer-symbol.
        FIND REGEX '^([A-Z_/][A-Z0-9_/]*|<[A-Z0-9_]+>)((->|=>|-)[A-Z0-9_/~]+)*$' IN target.
        CHECK sy-subrc = 0 AND target <> 'SPACE' AND target <> 'ABAP_TRUE' AND target <> 'ABAP_FALSE'.
        IF lines( watched ) >= 12. issue( 'LINK_LIMIT' ). CONTINUE. ENDIF.
        DATA(next_guard) = guards.
        IF next_guard IS INITIAL. next_guard = <link>-guards. ENDIF.
        IF backward = abap_true.
          APPEND VALUE #( name = target first = 1 last = i guards = next_guard ) TO watched.
        ELSE.
          APPEND VALUE #( name = target first = i last = count guards = next_guard ) TO watched.
        ENDIF.
        EXIT.
      ENDLOOP.
    ENDDO.
  ENDMETHOD.

  METHOD filter.
    IF flow = abap_true.
      APPEND VALUE #( name = answer-symbol first = 1 last = lines( steps ) ) TO watched.
      " 子过程只摘录直接出现的形参，间接候选不得成为首个提及点。
      IF local_only = abap_false. follow( abap_false ). follow( abap_true ). ENDIF.
      answer-message = '静态候选，states 按语句给出入口和正常继续后的最后写点，编号查 origins。0 是入口未知值。'
        && '判断只读当时入值。调用可能改写，不能假定不变。incomplete 含未解析写入或跨轮影响。请按物理位置核实原文。'.
    ELSE.
      answer-message = 'Static, not runtime. path_id links to paths.required at entry, not sufficient. FALSE negates the WHOLE condition. '
        && 'prior_exits are conditional alternatives before target_event. CHECK skips only if false. Verify other procedures separately.'.
      " 长过程从锚点附近开始，显式披露前方未展示的事件。再次从过程起点查可看完整前缀。
      IF options-anchor_line > 0.
        LOOP AT steps ASSIGNING FIELD-SYMBOL(<prior>).
          IF <prior>-event-end_line >= options-anchor_line. EXIT. ENDIF.
          IF <prior>-event-kind <> 'REFERENCE' AND <prior>-event-kind <> 'DECLARATION'.
            ADD 1 TO answer-earlier_events.
          ENDIF.
        ENDLOOP.
        answer-earlier_events = nmax( val1 = 0 val2 = answer-earlier_events - options-max_results DIV 4 ).
        IF answer-earlier_events > 0. issue( 'PREFIX_OMITTED_USE_PROCEDURE_START' ). ENDIF.
      ENDIF.
    ENDIF.
    DATA bytes TYPE i.
    LOOP AT steps ASSIGNING FIELD-SYMBOL(<s>).
      DATA(step_idx) = sy-tabix.
      DATA(e) = <s>-event.
      IF local_only = abap_true AND e-kind = 'DECLARATION'. CONTINUE. ENDIF.
      IF flow = abap_true.
        DATA(hit) = abap_false.
        DATA(call) = CONV abap_bool( boolc( e-kind = 'CALL' OR e-kind = 'DEFERRED_CALL' OR e-kind = 'SPECIAL_CALL' ) ).
        " 优先直接引用；命名实参的等号左边属于被调过程。
        LOOP AT watched INTO DATA(link) WHERE first <= step_idx AND last >= step_idx.
          CHECK compatible( left = link-guards right = e-guards ) = abap_true.
          LOOP AT <s>-words INTO DATA(raw).
            DATA(pos) = sy-tabix.
            IF pos < lines( <s>-words ) AND <s>-words[ pos + 1 ] = '=' AND
              ( call = abap_true OR ( e-effect = 'EXPRESSION_VERIFY' AND pos > 2 ) OR
                ( e-kind = 'READ_TABLE' AND pos > 3 ) ). CONTINUE. ENDIF.
            IF refers( token = clean( raw ) symbol = link-name ) = abap_true.
              hit = abap_true. EXIT.
            ENDIF.
          ENDLOOP.
          IF hit = abap_true. EXIT. ENDIF.
        ENDLOOP.
        " 隐式返回码的改变不一定在源码中出现 SY-SUBRC 这个字样。
        IF <s>-write_kind IS NOT INITIAL AND local_only IS INITIAL.
          hit = abap_true. link-name = answer-symbol.
        ENDIF.
        CHECK hit = abap_true.
        IF link-name <> answer-symbol. e-relation = |possible via { link-name } { e-relation }|. ENDIF.
      ELSE.
        CHECK e-kind <> 'REFERENCE' AND e-kind <> 'DECLARATION'.
      ENDIF.
      ADD 1 TO answer-match_count.
      CHECK answer-match_count - answer-earlier_events > options-offset.
      IF lines( answer-events ) >= options-max_results OR bytes >= 12000.
        answer-truncated = abap_true. answer-next_offset = options-offset + lines( answer-events ). CONTINUE.
      ENDIF.
      bytes = bytes + strlen( e-statement ) + strlen( e-guards ) + strlen( e-relation ) + 140.
      record_context( e-guards ).
      IF e-kind = 'CALL' OR e-kind = 'DEFERRED_CALL' OR e-kind = 'SPECIAL_CALL'.
        DATA(first_pair) = lines( answer-bindings ) + 1.
        IF step_idx = target_call OR line_exists( entry_calls[ table_line = step_idx ] ).
          first_pair = 1.
        ELSE.
          binding_map( <s> ).
        ENDIF.
        IF flow = abap_true.
          LOOP AT answer-bindings INTO DATA(pair) FROM first_pair.
            CHECK pair-call_line = e-line AND pair-call_col = e-col.
            CHECK refers( token = clean( pair-actual ) symbol = link-name ) = abap_true.
            e-relation = |{ e-relation } { pair-direction } { pair-formal } = { pair-actual }|.
            IF strlen( e-relation ) > 200. partial( 'PARAMETERS_PARTIAL' ). EXIT. ENDIF.
          ENDLOOP.
        ENDIF.
      ENDIF.
      IF local_only = abap_false. e-path_id = expose_path( <s>-route ). ENDIF.
      IF flow = abap_true AND local_only IS INITIAL.
        expose_state( step_idx ).
      ENDIF.
      APPEND e TO answer-events.
    ENDLOOP.
    IF answer-events IS NOT INITIAL AND NOT line_exists( answer-issues[ table_line = 'UNBALANCED_CONTROL_CONTEXT' ] ).
      " 退出条件单列，不修改事件总数或分页。与当前变量无关的检查也可能阻断后续调用。
      LOOP AT steps ASSIGNING FIELD-SYMBOL(<gate>) WHERE event-effect = 'LEAVE_PROCEDURE_IF_FALSE'.
        IF answer-anchor_status = 'EXACT_EVENT'.
          CHECK line_exists( answer-prior_exits[ line = <gate>-event-line col = <gate>-event-col ] ).
        ENDIF.
        IF lines( answer-block_stops ) >= 8. partial( 'BLOCK_STOPS_PARTIAL' ). EXIT. ENDIF.
        APPEND VALUE #( line = <gate>-event-line col = <gate>-event-col condition = <gate>-event-statement
          guards = <gate>-event-guards effect = <gate>-event-effect ) TO answer-block_stops.
        record_context( <gate>-event-guards ).
      ENDLOOP.
    ENDIF.
    " 较长页压缩时优先带出本页退出与循环边界。仍需回读条件及退出后的处理。
    IF flow = abap_false.
      DATA shown TYPE i.
      LOOP AT answer-events INTO DATA(jump) WHERE kind = 'EXIT_LOOP'.
        CHECK jump-relation CS '@'.
        answer-message = answer-message && | 第 { jump-line } 行 EXIT { jump-relation }。|.
        ADD 1 TO shown.
        IF shown = 3. EXIT. ENDIF.
      ENDLOOP.
    ENDIF.
    IF answer-observations IS NOT INITIAL.
      answer-message = answer-message && ' observations 仅标各路径的读取，producer 指待核调用或查找，实际入值见 states。'.
      IF line_exists( answer-observations[ role = 'CONDITION' basis = 'READ_HIT_OR_PRIOR' ] ).
        issue( 'CONDITION_WITHOUT_PROVEN_READ_HIT' ).
      ENDIF.
    ENDIF.
    IF answer-match_count = 0. answer-status = 'NOT_FOUND'.
    ELSEIF answer-events IS INITIAL. answer-status = 'PAGE_EXHAUSTED'. ENDIF.
  ENDMETHOD.
ENDCLASS.
