CLASS zcl_ai_enhancement DEFINITION PUBLIC CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             object_type TYPE string,
             object_name TYPE string,
             implementation_name TYPE string,
             package_name TYPE string,
           END OF ty_input,
           BEGIN OF ty_read_args,
             object_type TYPE string,
             object_name TYPE string,
             start_line TYPE i,
             end_line TYPE i,
             max_lines TYPE i,
           END OF ty_read_args,
           BEGIN OF ty_target,
             role TYPE string,
             block_id TYPE i,
             read_source_args TYPE ty_read_args,
             origin_include TYPE string,
             physical_line TYPE i,
             source_exists TYPE string,
             has_code TYPE string,
             implementation_name TYPE string, interface_name TYPE string, method_name TYPE string,
             active_flag TYPE string, runtime_status TYPE string,
           END OF ty_target,
           BEGIN OF ty_impl,
             name TYPE string,
             enhancement TYPE enhname,
             active_flag TYPE string,
             active_status_source TYPE string,
           END OF ty_impl,
           BEGIN OF ty_project,
             name TYPE modattr-name,
             status_raw TYPE modattr-status,
             status_source TYPE string,
           END OF ty_project,
           BEGIN OF ty_component,
             kind TYPE modsap-typ,
             name TYPE modsap-member,
           END OF ty_component,
           BEGIN OF ty_result,
             status TYPE string,
             message TYPE string,
             object_type TYPE string,
             object_name TYPE string,
             spot_name TYPE enhspotname,
             classic_definition TYPE string,
             classic_implementation TYPE string,
             filter_names TYPE string_table,
             filter_conditions TYPE enh_badiimpl_filter_value_it,
             filter_tree TYPE enh_badiimpl_filter_tree_it,
             filter_roots TYPE enh_badiimpl_filter_root_it,
             interface_name TYPE string,
             methods TYPE string_table,
             implementations_truncated TYPE abap_bool,
             implementations TYPE STANDARD TABLE OF ty_impl WITH EMPTY KEY,
             implementation_class TYPE string,
             multiple_use TYPE abap_bool,
             filter_type TYPE string,
             filter_status TYPE string,
             filter_values TYPE string_table,
             migration_spot TYPE string,
             migration_badi TYPE string,
             migration_implementation TYPE string,
             projects TYPE STANDARD TABLE OF ty_project WITH EMPTY KEY,
             components TYPE STANDARD TABLE OF ty_component WITH EMPTY KEY,
             blocks TYPE zcl_ai_enh_framework=>ty_blocks,
             source_targets TYPE STANDARD TABLE OF ty_target WITH EMPTY KEY,
             runtime_status TYPE string,
             notes TYPE string_table,
           END OF ty_result.
    TYPES: BEGIN OF ty_find_input,
             anchor_type TYPE string,
             anchor_name TYPE string,
             package_name TYPE string,
             max_results TYPE i,
             source_line TYPE i,
           END OF ty_find_input,
           BEGIN OF ty_site,
             statement_index TYPE i, start_column TYPE i,
             object_type TYPE string,
             evidence_kind TYPE string,
             exit_id TYPE string,
             form_name TYPE string,
             exit_function TYPE rs38l_fnam,
             caller_program TYPE progname,
             handle_name TYPE string, declaration_line TYPE i,
             declaration_program TYPE progname, interface_name TYPE string,
             method_name TYPE string,
             target_info_args TYPE ty_input,
             unresolved_reason TYPE string,
             program TYPE progname,
             source_package TYPE devclass,
             call_line TYPE i,
             name_line TYPE i,
             end_line TYPE i,
             read_source_args TYPE ty_read_args,
           END OF ty_site,
           ty_sites TYPE STANDARD TABLE OF ty_site WITH EMPTY KEY,
           BEGIN OF ty_found,
             info_args TYPE ty_input,
             definition_package TYPE devclass,
             sites TYPE ty_sites,
           END OF ty_found,
           BEGIN OF ty_attachment, name TYPE enhname, block_id TYPE i, END OF ty_attachment,
           BEGIN OF ty_option,
             statement_index TYPE i, start_column TYPE i,
             kind TYPE string, name TYPE string, spots TYPE string_table,
             host TYPE progname, declaration_end TYPE i, end_marker TYPE i,
             original TYPE ty_read_args, attachment_status TYPE string, attachments_complete TYPE abap_bool,
             implementations TYPE STANDARD TABLE OF ty_attachment WITH EMPTY KEY,
           END OF ty_option,
           ty_options TYPE STANDARD TABLE OF ty_option WITH EMPTY KEY,
           BEGIN OF ty_coverage,
             category TYPE string, state TYPE string, returned TYPE i,
             definition_count TYPE i, call_site_count TYPE i, unresolved_call_count TYPE i,
           END OF ty_coverage,
           BEGIN OF ty_binding,
             direction TYPE string, formal TYPE string, actual TYPE string, line TYPE i,
           END OF ty_binding,
           BEGIN OF ty_nearby_control,
             statement_index TYPE i, start_column TYPE i,
             line TYPE i, statement TYPE string,
           END OF ty_nearby_control,
           BEGIN OF ty_block_fact,
             statement_index TYPE i, start_column TYPE i,
             program TYPE progname,
             kind TYPE string, name TYPE string, line TYPE i, end_line TYPE i, statement TYPE string,
             bindings TYPE STANDARD TABLE OF ty_binding WITH EMPTY KEY,
             nearby_source TYPE ty_read_args,
             nearby_controls TYPE STANDARD TABLE OF ty_nearby_control WITH EMPTY KEY,
             branch_limited TYPE abap_bool,
             branch_path TYPE STANDARD TABLE OF ty_nearby_control WITH EMPTY KEY,
           END OF ty_block_fact,
           BEGIN OF ty_find_result,
             status TYPE string,
             message TYPE string,
             transaction_code TYPE tcode,
             transaction_kind TYPE string,
             entry_program TYPE progname,
             entry_include TYPE progname,
             entry_screen TYPE tstc-dypno,
             transaction_text TYPE tstct-ttext,
             effective_package TYPE devclass,
             block_name TYPE string,
             block_first_statement TYPE i, block_last_statement TYPE i,
             block_start TYPE i,
             block_end TYPE i,
             block_facts TYPE STANDARD TABLE OF ty_block_fact WITH EMPTY KEY,
             block_facts_limited TYPE abap_bool,
             block_bypasses TYPE zcl_ai_code_trace=>ty_bypasses, block_bypass_state TYPE string,
             options TYPE ty_options,
             coverage TYPE STANDARD TABLE OF ty_coverage WITH EMPTY KEY,
             index_candidates TYPE i, elapsed_ms TYPE i,
             scanned_sources TYPE i, form_lookup_reads TYPE i,
             excluded_sources TYPE i,
             unavailable_sources TYPE i,
             complete TYPE abap_bool,
             stop_reason TYPE string,
             matches TYPE STANDARD TABLE OF ty_found WITH EMPTY KEY,
             unresolved_calls TYPE ty_sites,
             perform_sites TYPE ty_sites,
             incomplete_forms TYPE i,
           END OF ty_find_result.
    METHODS find_enhancement IMPORTING input TYPE ty_find_input RETURNING VALUE(result) TYPE ty_find_result.
    METHODS get_enhancement_info IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
  PROTECTED SECTION.
    TYPES: BEGIN OF ty_call,
             statement_index TYPE i, start_column TYPE i,
             badi_statement TYPE string, handle_name TYPE string, declaration_line TYPE i,
             interface_method TYPE string, attribute TYPE abap_bool, declaration_program TYPE progname,
             name_col TYPE i, name_end_col TYPE i,
             is_customer_exit TYPE abap_bool,
             exit_id TYPE string,
             definition TYPE string,
             call_line TYPE i,
             name_line TYPE i,
             end_line TYPE i,
           END OF ty_call,
           ty_calls TYPE STANDARD TABLE OF ty_call WITH EMPTY KEY,
           ty_attr_indices TYPE STANDARD TABLE OF i WITH EMPTY KEY,
           ty_programs TYPE STANDARD TABLE OF progname WITH EMPTY KEY,
           BEGIN OF ty_include_edge, name TYPE progname, optional TYPE abap_bool, END OF ty_include_edge,
           ty_include_edges TYPE STANDARD TABLE OF ty_include_edge WITH EMPTY KEY.
    " 一次只解析一个物理源码单元；扫描器也可独立使用内存样例测试。
    METHODS scan_unit IMPORTING source TYPE string_table inspect_attributes TYPE abap_bool DEFAULT abap_false
                      EXPORTING calls TYPE ty_calls children TYPE ty_include_edges forms TYPE ty_sites options TYPE ty_options ok TYPE abap_bool.
    METHODS attribute_order IMPORTING calls TYPE ty_calls
                            EXPORTING indices TYPE ty_attr_indices limited TYPE abap_bool.
    METHODS include_master IMPORTING program TYPE progname RETURNING VALUE(master) TYPE progname.
    " 按仓库归属包检查显示权限；测试可用受限用户的等价权限替身。
    METHODS may_scan_program IMPORTING program TYPE progname RETURNING VALUE(allowed) TYPE abap_bool.
    METHODS can_display IMPORTING kind TYPE tadir-object name TYPE clike
                        RETURNING VALUE(allowed) TYPE abap_bool.
    METHODS locate_block IMPORTING source TYPE string_table source_line TYPE i
      EXPORTING block_name TYPE string block_start TYPE i block_end TYPE i
                first_statement TYPE i last_statement TYPE i.
    METHODS block_evidence IMPORTING source TYPE string_table request TYPE ty_find_input OPTIONAL
                           CHANGING result TYPE ty_find_result.
  PRIVATE SECTION.
    TYPES: BEGIN OF ty_owner,
             kind TYPE tadir-object,
             name TYPE tadir-obj_name,
             package TYPE devclass,
             subc TYPE trdir-subc,
           END OF ty_owner,
           ty_tokens TYPE STANDARD TABLE OF stokes WITH EMPTY KEY.
    METHODS statement_view IMPORTING source TYPE string_table first TYPE stokes stmt TYPE sstmnt ordinal TYPE i
                           RETURNING VALUE(view) TYPE ty_nearby_control.
    METHODS block_exits IMPORTING request TYPE ty_find_input tokens TYPE ty_tokens
                        CHANGING result TYPE ty_find_result.
    METHODS source_owner IMPORTING program TYPE progname RETURNING VALUE(owner) TYPE ty_owner.
    METHODS parse_instance IMPORTING tokens TYPE ty_tokens stmt TYPE sstmnt RETURNING VALUE(call) TYPE ty_call.
    METHODS link_attributes IMPORTING program TYPE progname master TYPE progname package TYPE devclass
                            EXPORTING limited TYPE abap_bool
                            CHANGING calls TYPE ty_calls.
    METHODS attribute_type IMPORTING source TYPE string_table attribute_name TYPE string row TYPE i col TYPE i
                           RETURNING VALUE(intf) TYPE string.
    METHODS resolve_exit IMPORTING master TYPE progname id TYPE string
                         EXPORTING smod TYPE modsap-name func TYPE rs38l_fnam reason TYPE string hidden TYPE abap_bool.
    METHODS collect_calls IMPORTING calls TYPE ty_calls program TYPE progname master TYPE progname owner TYPE ty_owner limit TYPE i
                          CHANGING result TYPE ty_find_result evidence_count TYPE i.
    METHODS collect_forms IMPORTING forms TYPE ty_sites program TYPE progname owner TYPE ty_owner limit TYPE i
                          CHANGING result TYPE ty_find_result evidence_count TYPE i.
    METHODS user_exit IMPORTING req TYPE ty_input CHANGING result TYPE ty_result.
    METHODS find_spot IMPORTING name TYPE string package TYPE string limit TYPE i CHANGING result TYPE ty_find_result.
    METHODS new_badi IMPORTING req TYPE ty_input CHANGING result TYPE ty_result.
    METHODS badi_method_targets IMPORTING impl_class TYPE seoclsname method_names TYPE string_table
                                CHANGING result TYPE ty_result.
    METHODS link_options CHANGING options TYPE ty_options.
    METHODS link_performs IMPORTING anchor TYPE progname single_include TYPE abap_bool scan_complete TYPE abap_bool
      anchor_children TYPE ty_include_edges anchor_definitions TYPE ty_sites package_filter TYPE string CHANGING result TYPE ty_find_result.
    METHODS in_main_program IMPORTING main TYPE progname program TYPE progname RETURNING VALUE(found) TYPE abap_bool.
    METHODS active_form_compiler IMPORTING main TYPE progname RETURNING VALUE(compiler) TYPE REF TO cl_abap_compiler.
    METHODS compiled_form IMPORTING compiler TYPE REF TO cl_abap_compiler main TYPE progname package_filter TYPE string
      requested_form TYPE string RETURNING VALUE(site) TYPE ty_site.
    METHODS active_include_exists IMPORTING program TYPE progname RETURNING VALUE(found) TYPE abap_bool.
    METHODS collect_peer_forms IMPORTING main TYPE progname anchor TYPE progname package TYPE devclass wanted TYPE ty_sites anchor_children TYPE ty_include_edges
                               CHANGING definitions TYPE ty_sites reads TYPE i reason TYPE string.
    METHODS collect_hooks IMPORTING hosts TYPE ty_programs limit TYPE i
                          CHANGING result TYPE ty_find_result evidence_count TYPE i.
    METHODS source_hooks IMPORTING name TYPE enhname CHANGING result TYPE ty_result.
    METHODS classic_badi IMPORTING definition TYPE rsexscrn-exit_name implementation TYPE rsexscrn-imp_name
                         CHANGING result TYPE ty_result.
    METHODS customer_exit IMPORTING definition TYPE modsap-name CHANGING result TYPE ty_result.
    METHODS exit_source IMPORTING func TYPE rs38l-name CHANGING result TYPE ty_result.
    METHODS target IMPORTING kind TYPE string name TYPE clike role TYPE string
                             origin TYPE clike OPTIONAL row TYPE i DEFAULT 0 verified TYPE string DEFAULT 'UNKNOWN'
                   RETURNING VALUE(item) TYPE ty_target.
ENDCLASS.

CLASS zcl_ai_enhancement IMPLEMENTATION.
  METHOD source_owner.
    DATA: part TYPE rs38l-include, pool TYPE rs38l-include, area TYPE rs38l-area,
          grp TYPE rs38l-area, ns TYPE rs38l-namespace, not_include TYPE c, member TYPE progname.
    SELECT SINGLE subc FROM trdir INTO owner-subc WHERE name = program.
    CHECK sy-subrc = 0.
    owner-kind = 'PROG'.
    owner-name = program.
    SELECT SINGLE devclass FROM tadir INTO owner-package
      WHERE pgmid = 'R3TR' AND object = 'PROG' AND obj_name = program.
    IF sy-subrc = 0. RETURN. ENDIF.
    " 函数组主程序/子 Include 通常没有独立 PROG 登记。
    " 同时核对函数组归属及实际包含关系，不能仅按 Include 名称前缀猜测。
    IF owner-subc = 'F'.
      CALL FUNCTION 'FUNCTION_INCLUDE_SPLIT' EXPORTING program = program
        IMPORTING namespace = ns group = grp EXCEPTIONS OTHERS = 1.
    ELSEIF owner-subc = 'I'.
      part = program.
      CALL FUNCTION 'FUNCTION_INCLUDE_SPLIT' IMPORTING namespace = ns group = grp
        no_function_include = not_include CHANGING include = part EXCEPTIONS OTHERS = 1.
    ELSE.
      RETURN.
    ENDIF.
    CHECK sy-subrc = 0 AND grp IS NOT INITIAL AND not_include IS INITIAL.
    CONCATENATE ns grp INTO area.
    CALL FUNCTION 'FUNCTION_INCLUDE_CONCATENATE' CHANGING complete_area = area program = pool EXCEPTIONS OTHERS = 1.
    CHECK sy-subrc = 0 AND pool IS NOT INITIAL.
    IF owner-subc = 'I'.
      SELECT SINGLE include FROM d010inc INTO member WHERE master = pool AND include = program.
      CHECK sy-subrc = 0.
    ELSE.
      CHECK program = pool.
    ENDIF.
    owner-kind = 'FUGR'.
    owner-name = area.
    SELECT SINGLE devclass FROM tadir INTO owner-package WHERE pgmid = 'R3TR' AND obj_name = area
      AND ( object = 'FUGR' OR object = 'FUGS' OR object = 'FUGX' ).
  ENDMETHOD.

  METHOD parse_instance.
    CONSTANTS method TYPE string VALUE 'CL_EXITHANDLER=>GET_INSTANCE'.
    DATA: idx TYPE i, first TYPE stokes, tok TYPE stokes, eq TYPE stokes, val TYPE stokes,
          after TYPE stokes, following TYPE stokes, level TYPE i, base TYPE i, i TYPE i,
          exit_value TYPE string, allowed_tail TYPE abap_bool, parentheses TYPE abap_bool.
    idx = stmt-from.
    READ TABLE tokens INDEX idx INTO first.
    CHECK sy-subrc = 0.
    IF first-str = 'CALL'.
      idx = idx + 1.
      CHECK idx <= stmt-to.
      READ TABLE tokens INDEX idx INTO tok.
      CHECK tok-str = 'METHOD'.
      idx = idx + 1.
    ENDIF.
    CHECK idx <= stmt-to.
    READ TABLE tokens INDEX idx INTO tok.
    IF tok-str = method && '('.
      parentheses = abap_true.
    ELSEIF tok-str <> method.
      RETURN.
    ENDIF.
    " 确认了类和方法后才建立调用证据。不能解析的参数保持空名，留给调用方标为待解析。
    call-call_line = first-row.
    call-end_line = stmt-trow.
    idx = idx + 1.
    IF idx <= stmt-to.
      READ TABLE tokens INDEX idx INTO tok.
      IF tok-str = '('.
        parentheses = abap_true.
        idx = idx + 1.
      ENDIF.
    ENDIF.
    IF parentheses = abap_true. base = 1. ENDIF.
    level = base.
    WHILE idx <= stmt-to.
      READ TABLE tokens INDEX idx INTO tok.
      IF level = base AND ( tok-str = 'IMPORTING' OR tok-str = 'CHANGING'
                         OR tok-str = 'RECEIVING' OR tok-str = 'EXCEPTIONS' ).
        RETURN.
      ENDIF.
      IF tok-str = 'EXIT_NAME' AND level = base.
        IF idx + 2 > stmt-to. RETURN. ENDIF.
        i = idx + 1.
        READ TABLE tokens INDEX i INTO eq.
        i = i + 1.
        READ TABLE tokens INDEX i INTO val.
        IF eq-str <> '='. RETURN. ENDIF.
        " 只接收一个完整的名称字面量，'ABC' && suffix 仍是动态表达式。
        IF i = stmt-to.
          allowed_tail = abap_true.
        ELSE.
          i = i + 1.
          READ TABLE tokens INDEX i INTO after.
          CASE after-str.
            WHEN ')' OR 'IMPORTING' OR 'CHANGING' OR 'RECEIVING' OR 'EXCEPTIONS'.
              allowed_tail = abap_true.
            WHEN OTHERS.
              IF i < stmt-to.
                i = i + 1.
                READ TABLE tokens INDEX i INTO following.
                allowed_tail = boolc( following-str = '=' AND after-str CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_' ).
              ENDIF.
          ENDCASE.
        ENDIF.
        IF allowed_tail = abap_false. RETURN. ENDIF.
        FIND FIRST OCCURRENCE OF REGEX '^''([A-Z0-9_/]+)''$' IN val-str SUBMATCHES exit_value.
        IF sy-subrc <> 0.
          FIND FIRST OCCURRENCE OF REGEX '^`([A-Z0-9_/]+)`$' IN val-str SUBMATCHES exit_value.
        ENDIF.
        IF sy-subrc = 0.
          call-definition = exit_value.
          call-name_line = val-row.
        ENDIF.
        RETURN.
      ENDIF.
      IF tok-str CP '*('.
        ADD 1 TO level.
      ELSEIF tok-str = ')'.
        SUBTRACT 1 FROM level.
      ENDIF.
      ADD 1 TO idx.
    ENDWHILE.
  ENDMETHOD.

  METHOD scan_unit.
    DATA: tokens TYPE ty_tokens, statements TYPE STANDARD TABLE OF sstmnt,
          stmt TYPE sstmnt, first TYPE stokes, second TYPE stokes, idx TYPE i,
          macro TYPE abap_bool, call TYPE ty_call, child TYPE progname.
    DATA: open_form TYPE i, site TYPE ty_site, form_name TYPE string, method_name TYPE string.
    DATA: stack TYPE STANDARD TABLE OF i WITH EMPTY KEY, option TYPE ty_option.
    TYPES: BEGIN OF ty_handle, name TYPE string, type_name TYPE string, row TYPE i, END OF ty_handle.
    DATA: handles TYPE HASHED TABLE OF ty_handle WITH UNIQUE KEY name, local_scope TYPE abap_bool, report_scope TYPE abap_bool,
          operands TYPE string_table, handle TYPE ty_handle, handle_name TYPE string, structure_depth TYPE i.
    DATA: global_aliases TYPE HASHED TABLE OF string WITH UNIQUE KEY table_line, local_aliases LIKE global_aliases.
    CLEAR: calls, children, forms, options, ok.
    SCAN ABAP-SOURCE source TOKENS INTO tokens STATEMENTS INTO statements WITHOUT TRMAC.
    CHECK sy-subrc <= 1.
    ok = abap_true.
    LOOP AT statements INTO stmt.
      DATA(ordinal) = sy-tabix.
      READ TABLE tokens INDEX stmt-from INTO first.
      CHECK sy-subrc = 0.
      IF first-str = 'DEFINE'. macro = abap_true. CONTINUE. ENDIF.
      IF first-str = 'END-OF-DEFINITION'. CLEAR macro. CONTINUE. ENDIF.
      CHECK macro IS INITIAL.
      CASE first-str.
        WHEN 'REPORT' OR 'PROGRAM'.
          report_scope = abap_true.
        WHEN 'FORM' OR 'METHOD' OR 'FUNCTION' OR 'ENDFORM' OR 'ENDMETHOD' OR 'ENDFUNCTION'.
          CLEAR: handles, local_scope, report_scope, local_aliases, structure_depth.
          IF first-str = 'FORM' OR first-str = 'FUNCTION' OR first-str = 'METHOD'. local_scope = abap_true. ENDIF.
          IF first-str = 'FORM' AND stmt-from + 2 <= stmt-to.
            idx = stmt-from + 2. READ TABLE tokens INDEX idx INTO second.
            IF second-str = 'DEFINITION'. CLEAR local_scope. ENDIF.
          ENDIF.
        WHEN 'AT' OR 'INITIALIZATION' OR 'END-OF-SELECTION' OR 'TOP-OF-PAGE' OR 'END-OF-PAGE' OR 'LOAD-OF-PROGRAM'.
          IF report_scope = abap_true. CLEAR: handles, report_scope. ENDIF.
        WHEN 'TYPES' OR 'CLASS' OR 'INTERFACE'.
          IF stmt-from < stmt-to.
            idx = stmt-from + 1. READ TABLE tokens INDEX idx INTO second.
            IF local_scope = abap_true. INSERT second-str INTO TABLE local_aliases.
            ELSE. INSERT second-str INTO TABLE global_aliases. ENDIF.
            IF first-str <> 'TYPES'. CLEAR: handles, report_scope. ENDIF.
          ENDIF.
        WHEN 'DATA' OR 'STATICS'.
          CHECK ( local_scope = abap_true OR report_scope = abap_true ) AND stmt-from < stmt-to.
          idx = stmt-from + 1. READ TABLE tokens INDEX idx INTO second.
          IF second-str = 'BEGIN'. ADD 1 TO structure_depth. CONTINUE. ENDIF.
          IF second-str = 'END'. IF structure_depth > 0. SUBTRACT 1 FROM structure_depth. ENDIF. CONTINUE. ENDIF.
          CHECK structure_depth = 0 AND stmt-to - stmt-from = 5.
          CLEAR operands.
          LOOP AT tokens INTO second FROM idx TO stmt-to. APPEND second-str TO operands. ENDLOOP.
          CHECK operands[ 2 ] = 'TYPE' AND operands[ 3 ] = 'REF' AND operands[ 4 ] = 'TO'.
          handle-name = operands[ 1 ]. handle-type_name = operands[ 5 ]. handle-row = first-row.
          INSERT handle INTO TABLE handles.
      ENDCASE.
      " 只关联同一可证明作用域中的直接声明。离开过程时清空，不把全局同名变量套入局部。
      IF report_scope = abap_true AND first-str = 'GET' AND stmt-from < stmt-to.
        idx = stmt-from + 1. READ TABLE tokens INDEX idx INTO second.
        IF second-str <> 'BADI'. CLEAR: handles, report_scope. ENDIF.
      ENDIF.
      IF ( first-str = 'GET' OR first-str = 'CALL' ) AND stmt-from < stmt-to.
        idx = stmt-from + 1.
        READ TABLE tokens INDEX idx INTO second.
        IF second-str = 'BADI' AND idx < stmt-to.
          idx = idx + 1.
          READ TABLE tokens INDEX idx INTO second.
          " 逻辑数据库也允许有名为 BADI 的节点。
          IF first-str = 'GET' AND ( second-str = 'LATE' OR second-str = 'FIELDS' ). CONTINUE. ENDIF.
          CLEAR call.
          call-badi_statement = |{ first-str }_BADI|.
          call-call_line = first-row.
          call-end_line = stmt-trow.
          CLEAR handle_name.
          call-name_line = second-row.
          IF first-str = 'GET'.
            FIND REGEX '^([A-Z_][A-Z0-9_]*)$' IN second-str SUBMATCHES handle_name.
            IF idx < stmt-to.
              idx = idx + 1. READ TABLE tokens INDEX idx INTO second.
              IF second-str = 'TYPE'. CLEAR handle_name. ENDIF.
            ENDIF.
          ELSE.
            " GET 和 CALL 各自留证，方法名取自调用操作数，不按变量名推断实现。
            FIND REGEX '^([A-Z_][A-Z0-9_]*)->([A-Z0-9_/~]+)$' IN second-str SUBMATCHES handle_name call-interface_method.
          ENDIF.
          call-handle_name = handle_name.
          READ TABLE handles WITH TABLE KEY name = handle_name INTO handle.
          IF sy-subrc = 0 AND NOT line_exists( local_aliases[ table_line = handle-type_name ] )
             AND NOT line_exists( global_aliases[ table_line = handle-type_name ] ).
            call-definition = handle-type_name.
            call-declaration_line = handle-row.
          ENDIF.
          call-statement_index = ordinal. call-start_column = first-col + 1.
          APPEND call TO calls.
          CONTINUE.
        ENDIF.
      ENDIF.
      " 直接调用、赋值右侧的方法调用与 CALL METHOD 共用同一份扫描结果。
      " 只取一个明确的调用头；动态操作数、嵌套及链式返回值不作隐式绑定。
      DATA receiver TYPE ty_call.
      CLEAR receiver.
      DATA explicit TYPE abap_bool. explicit = boolc( first-str = 'CALL' AND stmt-from + 2 <= stmt-to AND tokens[ stmt-from + 1 ]-str = 'METHOD' ).
      idx = stmt-from.
      IF explicit = abap_true OR ( stmt-from + 2 <= stmt-to AND tokens[ stmt-from + 1 ]-str = '=' ).
        idx = stmt-from + 2.
      ENDIF.
      READ TABLE tokens INDEX idx INTO second.
      IF sy-subrc = 0 AND second-str CS '->' AND ( explicit = abap_true OR second-str CP '*(' ).
        DATA(operand) = CONV string( second-str ).
        IF explicit = abap_false. operand = substring( val = operand len = strlen( operand ) - 1 ). ENDIF.
        CLEAR: handle_name, method_name.
        FIND REGEX '^([A-Z_][A-Z0-9_]*)->([A-Z_][A-Z0-9_]*)$'
          IN operand SUBMATCHES handle_name method_name.
        IF sy-subrc <> 0 AND inspect_attributes = abap_true.
          " 只把静态限定名列为候选。同一宿主编译绑定及物理属性声明通过后才进入定义核对。
          FIND REGEX '^([A-Z_/][A-Z0-9_/]*=>[A-Z_][A-Z0-9_]*)->([A-Z_][A-Z0-9_]*)$'
            IN operand SUBMATCHES handle_name method_name.
          IF sy-subrc = 0.
            receiver = VALUE #( handle_name = handle_name attribute = abap_true interface_method = method_name
              call_line = first-row name_line = second-row end_line = stmt-trow ).
          ENDIF.
        ELSEIF sy-subrc = 0.
          READ TABLE handles WITH TABLE KEY name = handle_name INTO handle.
          IF sy-subrc = 0 AND ( handle-type_name CP 'IF_EX_*' OR handle-type_name CP '/*/IF_EX_*' )
             AND NOT line_exists( local_aliases[ table_line = handle-type_name ] )
             AND NOT line_exists( global_aliases[ table_line = handle-type_name ] ).
            " 间接获取句柄时只保留本作用域内可证实的接口调用。
            receiver = VALUE #( handle_name = handle_name declaration_line = handle-row
              definition = handle-type_name interface_method = method_name
              call_line = first-row name_line = second-row end_line = stmt-trow ).
          ENDIF.
        ENDIF.
        IF inspect_attributes = abap_true AND receiver IS INITIAL AND handle_name IS NOT INITIAL AND method_name IS NOT INITIAL
           AND NOT line_exists( handles[ name = handle_name ] ) AND handle_name NS '=>' AND handle_name <> 'ME' AND handle_name <> 'SUPER'.
          " 省略类名的接收者只能凭活动编译器的唯一属性声明继续。
          receiver = VALUE #( handle_name = handle_name attribute = abap_true interface_method = method_name
            call_line = first-row name_line = second-row end_line = stmt-trow ).
        ENDIF.
        IF receiver-attribute = abap_true.
          receiver-name_col = second-col.
          receiver-name_end_col = second-col + strlen( operand ) - 1.
        ENDIF.
        IF explicit = abap_false AND receiver IS NOT INITIAL.
          receiver-statement_index = ordinal. receiver-start_column = first-col + 1.
          APPEND receiver TO calls.
          CONTINUE.
        ENDIF.
      ENDIF.
      CASE first-str.
        WHEN 'ENHANCEMENT-POINT' OR 'ENHANCEMENT-SECTION'.
          CHECK stmt-from + 3 <= stmt-to.
          CLEAR option.
          idx = stmt-from + 1. READ TABLE tokens INDEX idx INTO second.
          option-name = second-str.
          idx = idx + 1. READ TABLE tokens INDEX idx INTO second.
          CHECK second-str = 'SPOTS'.
          WHILE idx < stmt-to.
            ADD 1 TO idx. READ TABLE tokens INDEX idx INTO second.
            IF second-str = 'STATIC' OR second-str = 'INCLUDE' OR second-str = 'LOAD'. EXIT. ENDIF.
            APPEND second-str TO option-spots.
          ENDWHILE.
          option-statement_index = ordinal. option-start_column = first-col + 1.
          option-kind = first-str.
          option-original-start_line = first-row.
          option-declaration_end = stmt-trow.
          option-original-end_line = stmt-trow.
          APPEND option TO options.
          IF first-str = 'ENHANCEMENT-SECTION'. APPEND lines( options ) TO stack. ENDIF.
        WHEN 'END-ENHANCEMENT-SECTION'.
          CHECK stack IS NOT INITIAL.
          idx = stack[ lines( stack ) ]. DELETE stack INDEX lines( stack ).
          READ TABLE options INDEX idx ASSIGNING FIELD-SYMBOL(<opt>).
          <opt>-end_marker = first-row.
          <opt>-original-end_line = stmt-trow.
        WHEN 'FORM' OR 'PERFORM'.
          IF first-str = 'FORM'. CLEAR open_form. ENDIF.
          idx = stmt-from + 1.
          CHECK idx <= stmt-to.
          READ TABLE tokens INDEX idx INTO second.
          " 只接收静态名称。普通 FORM、动态 PERFORM 和宏内容不作为命名出口证据。
          CHECK second-str CP 'USEREXIT_*'.
          CLEAR: site, form_name.
          site-statement_index = ordinal. site-start_column = first-col + 1.
          site-name_line = second-row.
          IF first-str = 'FORM'.
            FIND REGEX '^USEREXIT_[A-Z0-9_]+$' IN second-str.
            CHECK sy-subrc = 0.
            site-form_name = second-str.
            site-evidence_kind = 'OPEN_FORM'.
          ELSE.
            FIND REGEX '^(USEREXIT_[A-Z0-9_]+)(\([A-Z0-9_/]+\))?$' IN second-str SUBMATCHES form_name.
            CHECK sy-subrc = 0.
            site-form_name = form_name.
            site-evidence_kind = 'PERFORM_SITE'.
            IF second-str <> form_name.
              site-unresolved_reason = 'EXTERNAL_OR_DYNAMIC_PROGRAM'.
            ELSEIF idx < stmt-to.
              idx = idx + 1. READ TABLE tokens INDEX idx INTO second.
              IF second-str <> 'USING' AND second-str <> 'CHANGING' AND second-str <> 'TABLES'
                 AND second-str <> 'ON' AND second-str <> 'IF'.
                site-unresolved_reason = 'EXTERNAL_OR_DYNAMIC_PROGRAM'.
              ENDIF.
            ENDIF.
          ENDIF.
          site-object_type = 'USER_EXIT'.
          site-read_source_args-start_line = first-row.
          site-end_line = stmt-trow.
          IF first-str = 'FORM'.
            " 前置签名声明没有正文。跨 Include 的定义也不能用猜测的结束行回读。
            idx = idx + 1.
            IF idx <= stmt-to.
              READ TABLE tokens INDEX idx INTO second.
              IF second-str = 'DEFINITION'. CONTINUE. ENDIF.
            ENDIF.
            APPEND site TO forms.
            open_form = lines( forms ).
          ELSE.
            site-call_line = first-row.
            APPEND site TO forms.
          ENDIF.
        WHEN 'ENDFORM'.
          IF open_form > 0.
            READ TABLE forms INDEX open_form ASSIGNING FIELD-SYMBOL(<form>).
            <form>-end_line = stmt-trow.
            <form>-evidence_kind = 'FORM_DEFINITION'.
            CLEAR open_form.
          ENDIF.
        WHEN 'INCLUDE'.
          CHECK stmt-from < stmt-to.
          idx = stmt-from + 1.
          READ TABLE tokens INDEX idx INTO second.
          CHECK second-str <> 'TYPE' AND second-str <> 'STRUCTURE'.
          child = second-str.
          CHECK child = second-str AND child IS NOT INITIAL.
          DATA(optional) = abap_false.
          IF idx + 2 = stmt-to.
            READ TABLE tokens INDEX ( idx + 1 ) INTO second.
            IF second-str = 'IF'.
              READ TABLE tokens INDEX stmt-to INTO second.
              optional = boolc( second-str = 'FOUND' ).
            ENDIF.
          ENDIF.
          APPEND VALUE #( name = child optional = optional ) TO children.
        WHEN 'CALL' OR 'CL_EXITHANDLER=>GET_INSTANCE' OR 'CL_EXITHANDLER=>GET_INSTANCE('.
          CLEAR call.
          idx = stmt-from + 1.
          IF first-str = 'CALL' AND idx <= stmt-to.
            READ TABLE tokens INDEX idx INTO second.
            IF second-str = 'CUSTOMER-FUNCTION'.
              call-is_customer_exit = abap_true.
              call-call_line = first-row.
              call-end_line = stmt-trow.
              idx = idx + 1.
              IF idx <= stmt-to.
                READ TABLE tokens INDEX idx INTO second.
                " 保留三字符静态出口号；其他写法保留调用位置供人工核实。
                FIND REGEX '^''([A-Z0-9_]{3})''$' IN second-str SUBMATCHES call-exit_id.
                IF sy-subrc = 0.
                  call-name_line = second-row.
                  IF idx < stmt-to.
                    idx = idx + 1.
                    READ TABLE tokens INDEX idx INTO second.
                    CASE second-str.
                      WHEN 'EXPORTING' OR 'IMPORTING' OR 'CHANGING' OR 'TABLES' OR 'EXCEPTIONS'.
                      WHEN OTHERS. CLEAR: call-exit_id, call-name_line.
                    ENDCASE.
                  ENDIF.
                ENDIF.
              ENDIF.
            ELSEIF second-str = 'METHOD' AND idx < stmt-to.
              idx = idx + 1. READ TABLE tokens INDEX idx INTO second.
              " 方法名与直接写法统一按作用域和接口声明绑定。
              call = receiver.
            ENDIF.
          ENDIF.
          IF call-call_line = 0.
            call = parse_instance( tokens = tokens stmt = stmt ).
          ENDIF.
          IF call-call_line > 0.
            call-statement_index = ordinal. call-start_column = first-col + 1.
            APPEND call TO calls.
          ENDIF.
      ENDCASE.
    ENDLOOP.
  ENDMETHOD.

  METHOD include_master.
    " 单独查 Include 时没有调用上下文；共享 Include 不能挑一个主程序猜出口名。
    DATA masters TYPE ty_programs.
    SELECT DISTINCT d~master INTO TABLE masters UP TO 2 ROWS
      FROM d010inc AS d INNER JOIN trdir AS t ON t~name = d~master
      WHERE d~include = program AND t~subc <> 'I'.
    CHECK lines( masters ) = 1.
    READ TABLE masters INDEX 1 INTO DATA(candidate).
    DATA(owner) = source_owner( candidate ).
    IF owner-package IS NOT INITIAL AND can_display( kind = owner-kind name = owner-name ) = abap_true.
      master = candidate.
    ENDIF.
  ENDMETHOD.

  METHOD attribute_type.
    " DA 定义坐标指向具体成员。链式 CLASS-DATA 的首词可能在很早的另一行。
    DATA tokens TYPE ty_tokens.
    DATA statements TYPE STANDARD TABLE OF sstmnt WITH EMPTY KEY.
    SCAN ABAP-SOURCE source TOKENS INTO tokens STATEMENTS INTO statements WITHOUT TRMAC.
    CHECK sy-subrc <= 1.
    LOOP AT statements INTO DATA(st).
      CHECK st-from > 0 AND st-to <= lines( tokens ) AND st-to >= st-from + 5.
      CHECK tokens[ st-from ]-str = 'CLASS-DATA'.
      DATA(pos) = st-from + 1.
      DATA(attr) = tokens[ pos ].
      CHECK attr-row = row AND attr-col = col AND attr-str = attribute_name.
      DATA(parts) = VALUE string_table( ).
      LOOP AT tokens INTO DATA(t) FROM pos TO st-to.
        APPEND t-str TO parts.
      ENDLOOP.
      CHECK lines( parts ) = 5 OR ( lines( parts ) = 6 AND parts[ 6 ] = 'READ-ONLY' ).
      CHECK parts[ 2 ] = 'TYPE' AND parts[ 3 ] = 'REF' AND parts[ 4 ] = 'TO'.
      DATA(type_name) = parts[ 5 ].
      FIND REGEX '^(/[A-Z0-9_]+/)?IF_EX_[A-Z0-9_]+$' IN type_name.
      CHECK sy-subrc = 0 AND strlen( type_name ) <= 30.
      intf = type_name.
      RETURN.
    ENDLOOP.
  ENDMETHOD.

  METHOD attribute_order.
    " 保留调用的源码顺序。编译器查询优先使用显式类名，不能让无关的普通调用耗尽全部名额。
    CLEAR: indices, limited.
    DO 2 TIMES.
      DATA(pass) = sy-index.
      LOOP AT calls ASSIGNING FIELD-SYMBOL(<site>) WHERE attribute = abap_true.
        IF ( pass = 1 AND <site>-handle_name NS '=>' ) OR ( pass = 2 AND <site>-handle_name CS '=>' ). CONTINUE. ENDIF.
        IF lines( indices ) >= 8. limited = abap_true. RETURN. ENDIF.
        DATA(slot) = sy-tabix.
        APPEND slot TO indices.
      ENDLOOP.
    ENDDO.
  ENDMETHOD.

  METHOD link_attributes.
    DATA indices TYPE ty_attr_indices.
    attribute_order( EXPORTING calls = calls IMPORTING indices = indices limited = limited ).
    " 仅沿唯一活动宿主做有界定点回读。不推断实现类、激活或运行命中。
    CHECK master IS NOT INITIAL AND package IS NOT INITIAL.
    DATA(main_owner) = source_owner( master ).
    CHECK main_owner-package = package AND in_main_program( main = master program = program ) = abap_true.
    DATA: refs TYPE scr_refs, err TYPE abap_bool, abort TYPE abap_bool,
          source TYPE string_table, total TYPE i.
    TRY.
        DATA(compiler) = active_form_compiler( master ).
        CHECK compiler IS BOUND.
        LOOP AT indices INTO DATA(slot).
          READ TABLE calls ASSIGNING FIELD-SYMBOL(<call>) INDEX slot.
          CHECK sy-subrc = 0 AND <call>-name_end_col > <call>-name_col.
          SPLIT <call>-handle_name AT '=>' INTO DATA(cls) DATA(attr).
          " 编译器按属性与方法的起始列分别取名，禁止拼接同行其他调用的同名对象。
          DATA: full TYPE string, bound_method TYPE string.
          DATA(attr_col) = <call>-name_col.
          IF <call>-handle_name CS '=>'.
            attr_col = attr_col + strlen( cls ) + 2.
          ELSE.
            attr = <call>-handle_name.
          ENDIF.
          DATA(method_col) = <call>-name_end_col + 1 - strlen( <call>-interface_method ).
          CLEAR: full, bound_method, refs, err, abort.
          compiler->get_full_name_for_position( EXPORTING p_include = program p_line = <call>-name_line p_column = attr_col
            IMPORTING p_full_name = full p_error = err p_abort = abort EXCEPTIONS OTHERS = 1 ).
          CHECK sy-subrc = 0 AND err IS INITIAL AND abort IS INITIAL.
          IF <call>-handle_name CS '=>'.
            CHECK full = '\PR:' && |{ master }| && '\TY:' && cls && '\DA:' && attr.
          ELSE.
            CHECK full CP |\\PR:{ master }\\TY:*\\DA:{ attr }|.
          ENDIF.
          compiler->get_full_name_for_position( EXPORTING p_include = program p_line = <call>-name_line p_column = method_col
            IMPORTING p_full_name = bound_method p_error = err p_abort = abort EXCEPTIONS OTHERS = 1 ).
          CHECK sy-subrc = 0 AND err IS INITIAL AND abort IS INITIAL AND bound_method CP '\TY:*\ME:*'.
          compiler->get_single_ref( EXPORTING p_full_name = full p_grade = cl_abap_compiler=>grade_definition
            IMPORTING p_result = refs p_error = err p_abort = abort EXCEPTIONS OTHERS = 1 ).
          CHECK sy-subrc = 0 AND err IS INITIAL AND abort IS INITIAL AND lines( refs ) = 1.
          LOOP AT refs INTO DATA(ref) WHERE tag = 'DA' AND grade = cl_abap_compiler=>grade_definition.
            CHECK ref-statement IS BOUND AND ref-statement->source_info IS BOUND AND ref-line > 0.
            DATA(physical) = CONV progname( ref-statement->source_info->name ).
            CHECK physical = ref-statement->source_info->name AND in_main_program( main = master program = physical ) = abap_true.
            DATA(owner) = source_owner( physical ).
            CHECK owner-package = package AND can_display( kind = owner-kind name = owner-name ) = abap_true
              AND may_scan_program( physical ) = abap_true.
            READ REPORT physical INTO source STATE 'A'.
            CHECK sy-subrc = 0 AND ref-line <= lines( source ).
            total = total + lines( source ).
            IF total > 24000. limited = abap_true. RETURN. ENDIF.
            DATA(intf) = attribute_type( source = source attribute_name = attr row = CONV #( ref-line ) col = CONV #( ref-column ) ).
            CHECK intf IS NOT INITIAL.
            CHECK bound_method = '\TY:' && intf && '\ME:' && <call>-interface_method.
            <call>-definition = intf.
            <call>-declaration_program = physical.
            <call>-declaration_line = ref-line.
          ENDLOOP.
        ENDLOOP.
      CATCH cx_root.
        " 不可用时保持未解析，仍由原块提取逻辑返回调用位置。
        RETURN.
    ENDTRY.
  ENDMETHOD.

  METHOD resolve_exit.
    DATA: names TYPE STANDARD TABLE OF modsap-name, candidate TYPE string, area TYPE enlfdir-area.
    CLEAR: smod, func, reason, hidden.
    IF id IS INITIAL. reason = 'NON_LITERAL_EXIT_ID'. RETURN. ENDIF.
    IF master IS INITIAL. reason = 'MAIN_PROGRAM_UNRESOLVED'. RETURN. ENDIF.
    candidate = |EXIT_{ master }_{ id }|.
    func = candidate.
    IF func = candidate.
      " 同时核对实际函数和 SMOD 的 E 类组件；仅命名匹配不足以确认增强。
      SELECT DISTINCT m~name INTO TABLE names UP TO 2 ROWS FROM modsap AS m
        INNER JOIN tfdir AS f ON f~funcname = m~member
        WHERE m~typ = 'E' AND m~member = func.
    ENDIF.
    IF lines( names ) <> 1.
      CLEAR func.
      reason = 'NO_UNIQUE_SMOD_COMPONENT'.
      RETURN.
    ENDIF.
    READ TABLE names INDEX 1 INTO smod.
    SELECT SINGLE area FROM enlfdir INTO area WHERE funcname = func.
    IF sy-subrc <> 0 OR can_display( kind = 'FUGR' name = area ) = abap_false
                     OR can_display( kind = 'SMOD' name = smod ) = abap_false.
      CLEAR: smod, func.
      hidden = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD collect_calls.
    DATA: site TYPE ty_site, found TYPE ty_found, def TYPE sxs_attr-exit_name,
          verified TYPE tadir-obj_name, package TYPE devclass, smod TYPE modsap-name,
          kind TYPE tadir-object, hidden TYPE abap_bool.
    TYPES: BEGIN OF ty_badi, name TYPE enhbadiid, package TYPE devclass, hidden TYPE abap_bool, END OF ty_badi.
    DATA: checked TYPE HASHED TABLE OF ty_badi WITH UNIQUE KEY name, spot TYPE enhspotname, defs TYPE enh_badi_data_it, error TYPE string.
    DATA: interface_name TYPE sxs_inter-inter_name, definitions TYPE STANDARD TABLE OF sxs_inter-exit_name WITH EMPTY KEY.
    FIELD-SYMBOLS <found> TYPE ty_found.
    LOOP AT calls INTO DATA(call).
      CLEAR: site, verified, package, hidden.
      site-evidence_kind = 'CALL_SITE'.
      site-object_type = 'CLASSIC_BADI'.
      kind = 'SXSD'.
      site-program = program.
      site-source_package = owner-package.
      site-statement_index = call-statement_index. site-start_column = call-start_column.
      site-call_line = call-call_line.
      site-name_line = call-name_line.
      site-end_line = call-end_line.
      site-read_source_args-object_type = 'INCL'.
      IF owner-subc <> 'I'. site-read_source_args-object_type = 'PROG'. ENDIF.
      site-read_source_args-object_name = program.
      site-read_source_args-start_line = call-call_line.
      site-read_source_args-end_line = call-end_line.
      site-read_source_args-max_lines = 80.
      UNASSIGN <found>.
      IF call-badi_statement IS NOT INITIAL.
        site-object_type = 'NEW_BADI'.
        site-evidence_kind = call-badi_statement.
        site-method_name = call-interface_method.
        site-caller_program = master.
        site-unresolved_reason = 'HANDLE_TYPE_UNRESOLVED'.
        site-handle_name = call-handle_name.
        IF call-definition IS NOT INITIAL.
          DATA(key) = CONV enhbadiid( call-definition ).
          IF key = call-definition.
            READ TABLE checked WITH TABLE KEY name = key ASSIGNING FIELD-SYMBOL(<badi>).
            IF sy-subrc <> 0.
              INSERT VALUE #( name = key ) INTO TABLE checked ASSIGNING <badi>.
              SELECT SINGLE enhspotname FROM badi_spot INTO spot WHERE badi_name = key.
              IF sy-subrc = 0.
                IF can_display( kind = 'ENHS' name = spot ) = abap_false.
                  <badi>-hidden = abap_true.
                ELSE.
                  zcl_ai_enh_framework=>badi_definitions( EXPORTING spot = spot IMPORTING defs = defs error = error ).
                  IF error IS INITIAL AND line_exists( defs[ badi_name = key ] ).
                    SELECT SINGLE devclass FROM tadir INTO <badi>-package WHERE pgmid = 'R3TR' AND object = 'ENHS' AND obj_name = spot.
                  ENDIF.
                ENDIF.
              ENDIF.
            ENDIF.
            IF <badi>-hidden = abap_true. CONTINUE. ENDIF.
            IF <badi>-package IS NOT INITIAL.
              verified = key. package = <badi>-package. site-declaration_line = call-declaration_line.
              site-declaration_program = program.
              CLEAR site-unresolved_reason.
            ENDIF.
          ENDIF.
        ENDIF.
      ELSEIF call-is_customer_exit = abap_true.
        site-object_type = 'CUSTOMER_EXIT'.
        kind = 'SMOD'.
        site-exit_id = call-exit_id.
        site-caller_program = master.
        resolve_exit( EXPORTING master = master id = call-exit_id
                      IMPORTING smod = smod func = site-exit_function reason = site-unresolved_reason hidden = hidden ).
        IF hidden = abap_true. CONTINUE. ENDIF.
        verified = smod.
      ELSEIF call-interface_method IS NOT INITIAL.
        " 无法核对的静态属性由块扫描按原样保留调用、参数和未解状态。
        CHECK call-definition IS NOT INITIAL.
        interface_name = call-definition.
        IF interface_name = call-definition.
          SELECT exit_name FROM sxs_inter INTO TABLE definitions UP TO 2 ROWS WHERE inter_name = interface_name.
        ELSE.
          CLEAR definitions.
        ENDIF.
        IF lines( definitions ) <> 1. CONTINUE. ENDIF.
        def = definitions[ 1 ].
        IF can_display( kind = 'SXSD' name = def ) = abap_false
           OR can_display( kind = 'INTF' name = interface_name ) = abap_false.
          CONTINUE.
        ENDIF.
        verified = def.
        site-evidence_kind = 'TYPED_INTERFACE_CALL'.
        site-handle_name = call-handle_name.
        site-declaration_line = call-declaration_line.
        site-method_name = call-interface_method.
        site-caller_program = master.
        site-declaration_program = COND #( WHEN call-attribute = abap_true THEN call-declaration_program ELSE program ).
        site-interface_name = interface_name.
      ELSEIF call-definition IS NOT INITIAL.
        def = call-definition.
        IF def = call-definition.
          SELECT SINGLE exit_name FROM sxs_attr INTO verified WHERE exit_name = def.
        ENDIF.
        IF verified IS INITIAL.
          site-unresolved_reason = 'NO_CLASSIC_BADI_DEFINITION'.
        ELSEIF can_display( kind = 'SXSD' name = def ) = abap_false.
          CONTINUE.
        ENDIF.
      ELSE.
        site-unresolved_reason = 'STATIC_NAME_UNRESOLVED'.
      ENDIF.
      IF verified IS NOT INITIAL.
        READ TABLE result-matches ASSIGNING <found> WITH KEY info_args-object_type = site-object_type
                                                            info_args-object_name = verified.
        IF sy-subrc <> 0.
          IF lines( result-matches ) >= limit.
            result-stop_reason = 'MAX_RESULTS'.
            RETURN.
          ENDIF.
          IF package IS INITIAL.
            SELECT SINGLE devclass FROM tadir INTO package WHERE pgmid = 'R3TR' AND object = kind AND obj_name = verified.
          ENDIF.
        ENDIF.
      ENDIF.
      IF evidence_count >= 500.
        result-stop_reason = 'MAX_EVIDENCE'.
        RETURN.
      ENDIF.
      IF <found> IS NOT ASSIGNED AND verified IS NOT INITIAL.
        CLEAR found.
        found-info_args-object_type = site-object_type.
        found-info_args-object_name = verified.
        found-definition_package = package.
        APPEND found TO result-matches ASSIGNING <found>.
      ENDIF.
      IF <found> IS ASSIGNED.
        site-target_info_args = <found>-info_args.
        APPEND site TO <found>-sites.
      ELSE.
        APPEND site TO result-unresolved_calls.
      ENDIF.
      ADD 1 TO evidence_count.
    ENDLOOP.
  ENDMETHOD.

  METHOD collect_forms.
    LOOP AT forms INTO DATA(site).
      IF site-evidence_kind = 'OPEN_FORM'.
        ADD 1 TO result-incomplete_forms.
        CONTINUE.
      ENDIF.
      IF site-evidence_kind = 'FORM_DEFINITION' AND lines( result-matches ) >= limit.
        result-stop_reason = 'MAX_RESULTS'. RETURN.
      ENDIF.
      IF evidence_count >= 500. result-stop_reason = 'MAX_EVIDENCE'. RETURN. ENDIF.
      site-program = program.
      site-source_package = owner-package.
      site-read_source_args-object_type = 'PROG'.
      IF owner-subc = 'I'. site-read_source_args-object_type = 'INCL'. ENDIF.
      site-read_source_args-object_name = program.
      site-read_source_args-end_line = site-end_line.
      site-read_source_args-max_lines = 80.
      IF site-evidence_kind = 'PERFORM_SITE'.
        " 调用与定义可位于不同程序。保留调用证据，不按同名直接关联实现。
        APPEND site TO result-perform_sites.
      ELSE.
        DATA found TYPE ty_found.
        CLEAR found.
        found-info_args-object_type = 'USER_EXIT'.
        found-info_args-object_name = program.
        found-info_args-implementation_name = site-form_name.
        found-definition_package = owner-package.
        APPEND site TO found-sites.
        APPEND found TO result-matches.
      ENDIF.
      ADD 1 TO evidence_count.
    ENDLOOP.
  ENDMETHOD.

  METHOD active_include_exists.
    DATA active_program TYPE progname.
    SELECT SINGLE progname FROM reposrc INTO active_program WHERE progname = program AND r3state = 'A'.
    found = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD collect_peer_forms.
    DATA: pending TYPE ty_include_edges, children TYPE ty_include_edges, visited TYPE HASHED TABLE OF progname WITH UNIQUE KEY table_line,
          source TYPE string_table, forms TYPE ty_sites, ok TYPE abap_bool, member TYPE progname, cursor TYPE i VALUE 1.
    " 编译索引还含 BAdI 生成程序。沿活动 INCLUDE 语句遍历，只用索引校验真实归属。
    " 入口 Include 已扫描，复用它的子 Include。整个补查最多读取 32 份源码并检查 160 个不同宿主。
    APPEND VALUE #( name = main ) TO pending. APPEND LINES OF anchor_children TO pending.
    INSERT anchor INTO TABLE visited.
    WHILE cursor <= lines( pending ).
      DATA(edge) = pending[ cursor ]. ADD 1 TO cursor.
      DATA(peer) = edge-name.
      IF edge-optional = abap_true AND active_include_exists( peer ) = abap_false. CONTINUE. ENDIF.
      INSERT peer INTO TABLE visited.
      IF sy-subrc <> 0. CONTINUE. ENDIF.
      IF lines( visited ) > 161. reason = 'FORM_LOOKUP_LIMIT'. RETURN. ENDIF.
      IF peer <> main.
        SELECT SINGLE include FROM d010inc INTO member WHERE master = main AND include = peer.
        IF sy-subrc <> 0. CONTINUE. ENDIF.
      ENDIF.
      DATA(owner) = source_owner( peer ).
      IF owner-package IS INITIAL. reason = 'FORM_SCOPE_INCOMPLETE'. CONTINUE. ENDIF.
      CHECK owner-package = package.
      CHECK can_display( kind = owner-kind name = owner-name ) = abap_true AND may_scan_program( peer ) = abap_true.
      IF reads >= 32. reason = 'FORM_LOOKUP_LIMIT'. RETURN. ENDIF.
      ADD 1 TO reads.
      READ REPORT peer INTO source STATE 'A'.
      IF sy-subrc <> 0. reason = 'FORM_SCOPE_INCOMPLETE'. CONTINUE. ENDIF.
      scan_unit( EXPORTING source = source IMPORTING forms = forms children = children ok = ok ).
      IF ok IS INITIAL. reason = 'FORM_SCOPE_INCOMPLETE'. CONTINUE. ENDIF.
      APPEND LINES OF children TO pending.
      LOOP AT forms INTO DATA(def) WHERE evidence_kind <> 'PERFORM_SITE'.
        CHECK line_exists( wanted[ form_name = def-form_name unresolved_reason = '' ] ).
        def-program = peer. APPEND def TO definitions.
      ENDLOOP.
    ENDWHILE.
  ENDMETHOD.

  METHOD in_main_program.
    CHECK main IS NOT INITIAL AND program IS NOT INITIAL.
    IF program = main. found = abap_true. RETURN. ENDIF.
    DATA member TYPE progname.
    SELECT SINGLE include INTO member FROM d010inc WHERE master = main AND include = program.
    found = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD active_form_compiler.
    CHECK main IS NOT INITIAL AND may_scan_program( main ) = abap_true.
    DATA inactive TYPE progname.
    SELECT SINGLE progname INTO inactive FROM reposrc WHERE progname = main AND r3state = 'I'.
    CHECK sy-subrc <> 0.
    SELECT SINGLE r~progname INTO inactive FROM d010inc AS i INNER JOIN reposrc AS r
      ON r~progname = i~include WHERE i~master = main AND r~r3state = 'I'.
    CHECK sy-subrc <> 0.
    CREATE OBJECT compiler EXPORTING p_name = main EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0. CLEAR compiler. ENDIF.
  ENDMETHOD.

  METHOD compiled_form.
    CHECK compiler IS BOUND.
    DATA: refs TYPE scr_refs, error TYPE abap_bool, abort TYPE abap_bool,
          source TYPE string_table, forms TYPE ty_sites, ok TYPE abap_bool.
    " 静态本地 PERFORM 绑定到主程序命名空间，按确切名称取定义引用。
    DATA(full_name) = '\PR:' && |{ main }| && '\FO:' && requested_form.
    compiler->get_single_ref( EXPORTING p_full_name = full_name p_grade = cl_abap_compiler=>grade_definition
      IMPORTING p_result = refs p_error = error p_abort = abort EXCEPTIONS OTHERS = 1 ).
    CHECK sy-subrc = 0 AND error = abap_false AND abort = abap_false.
    LOOP AT refs INTO DATA(ref) WHERE tag = 'FO' AND grade = cl_abap_compiler=>grade_definition.
      CHECK ref-statement IS BOUND AND ref-statement->source_info IS BOUND AND ref-line > 0.
      DATA(physical) = CONV progname( ref-statement->source_info->name ).
      CHECK physical = ref-statement->source_info->name AND in_main_program( main = main program = physical ) = abap_true.
      DATA(owner) = source_owner( physical ).
      CHECK owner-package IS NOT INITIAL AND ( package_filter IS INITIAL OR owner-package = package_filter )
        AND can_display( kind = owner-kind name = owner-name ) = abap_true
        AND may_scan_program( physical ) = abap_true.
      READ REPORT physical INTO source STATE 'A'.
      CHECK sy-subrc = 0.
      scan_unit( EXPORTING source = source IMPORTING forms = forms ok = ok ).
      CHECK ok = abap_true.
      DELETE forms WHERE form_name <> requested_form OR evidence_kind = 'PERFORM_SITE'.
      " 编译器声明仍需与活动物理源码的完整 FORM 正文核对。
      CHECK lines( forms ) = 1 AND line_exists( forms[ evidence_kind = 'FORM_DEFINITION' name_line = ref-line ] ).
      IF site IS NOT INITIAL.
        IF site-program = physical AND site-name_line = ref-line. CONTINUE. ENDIF.
        CLEAR site. RETURN.
      ENDIF.
      site = forms[ 1 ].
      site-program = physical.
      site-source_package = owner-package.
      site-read_source_args-object_type = COND #( WHEN owner-subc = 'I' THEN 'INCL' ELSE 'PROG' ).
    ENDLOOP.
  ENDMETHOD.

  METHOD link_performs.
    TYPES: BEGIN OF ty_link, name TYPE string, target TYPE ty_input, reason TYPE string, END OF ty_link.
    DATA: links TYPE HASHED TABLE OF ty_link WITH UNIQUE KEY name,
          definitions TYPE ty_sites, main TYPE progname, reason TYPE string, candidate TYPE ty_site.
    DATA: compiler TYPE REF TO cl_abap_compiler, compiler_tried TYPE abap_bool, compiler_checks TYPE i.
    CHECK line_exists( result-perform_sites[ unresolved_reason = '' ] ).
    main = anchor.
    IF single_include = abap_true.
      main = include_master( anchor ).
      IF main IS NOT INITIAL AND may_scan_program( main ) = abap_false. CLEAR main. ENDIF.
    ENDIF.
    IF main IS INITIAL. reason = 'MAIN_PROGRAM_UNRESOLVED'.
    ELSEIF scan_complete = abap_false. reason = 'FORM_SCOPE_INCOMPLETE'. ENDIF.
    IF reason IS INITIAL.
      LOOP AT result-matches INTO DATA(hit) WHERE info_args-object_type = 'USER_EXIT'.
        APPEND LINES OF hit-sites TO definitions.
      ENDLOOP.
      APPEND LINES OF anchor_definitions TO definitions.
      IF single_include = abap_true.
        collect_peer_forms( EXPORTING main = main anchor = anchor package = result-effective_package wanted = result-perform_sites anchor_children = anchor_children
                            CHANGING definitions = definitions reads = result-form_lookup_reads reason = reason ).
      ENDIF.
    ENDIF.
    LOOP AT result-perform_sites ASSIGNING FIELD-SYMBOL(<site>) WHERE unresolved_reason IS INITIAL.
      IF in_main_program( main = main program = <site>-program ) = abap_false.
        <site>-unresolved_reason = 'MAIN_PROGRAM_UNRESOLVED'. CONTINUE.
      ENDIF.
      <site>-caller_program = main.
      READ TABLE links WITH TABLE KEY name = <site>-form_name ASSIGNING FIELD-SYMBOL(<link>).
      IF sy-subrc <> 0.
        INSERT VALUE #( name = <site>-form_name reason = 'NO_UNIQUE_VISIBLE_FORM' ) INTO TABLE links ASSIGNING <link>.
        CLEAR candidate.
        IF reason IS INITIAL.
          DATA(count) = 0.
          LOOP AT definitions INTO DATA(def) WHERE form_name = <site>-form_name.
            ADD 1 TO count. candidate = def.
          ENDLOOP.
          IF count <> 1 OR candidate-evidence_kind <> 'FORM_DEFINITION'
            OR in_main_program( main = main program = candidate-program ) = abap_false.
            CLEAR candidate.
          ENDIF.
        ELSE.
          <link>-reason = reason.
        ENDIF.
        IF candidate IS INITIAL AND compiler_checks < 32.
          IF compiler_tried = abap_false.
            compiler = active_form_compiler( main ). compiler_tried = abap_true.
          ENDIF.
          ADD 1 TO compiler_checks.
          candidate = compiled_form( compiler = compiler main = main package_filter = package_filter requested_form = <site>-form_name ).
        ENDIF.
        IF candidate IS NOT INITIAL.
          <link>-target = VALUE #( object_type = 'USER_EXIT' object_name = candidate-program
            implementation_name = <site>-form_name package_name = package_filter ).
          CLEAR <link>-reason.
        ENDIF.
      ENDIF.
      <site>-target_info_args = <link>-target. <site>-unresolved_reason = <link>-reason.
    ENDLOOP.
  ENDMETHOD.

  METHOD user_exit.
    DATA: program TYPE progname, source TYPE string_table, forms TYPE ty_sites, ok TYPE abap_bool,
          site TYPE ty_site, main TYPE progname.
    program = req-object_name.
    FIND REGEX '^USEREXIT_[A-Z0-9_]+$' IN req-implementation_name.
    IF sy-subrc <> 0 OR program IS INITIAL OR program <> req-object_name OR req-object_name CA ' *?%'
      OR req-package_name CA ' *?%' OR strlen( req-package_name ) > 30.
      result-message = 'Use the exact physical source name and a USEREXIT_ FORM name.'. RETURN.
    ENDIF.
    DATA(owner) = source_owner( program ).
    IF owner-package IS INITIAL OR can_display( kind = owner-kind name = owner-name ) = abap_false
       OR may_scan_program( program ) = abap_false.
      result-message = 'Source unavailable or display access denied.'. RETURN.
    ENDIF.
    IF req-package_name IS NOT INITIAL AND owner-package <> req-package_name.
      result-message = 'Source is outside the requested package.'. RETURN.
    ENDIF.
    READ REPORT program INTO source STATE 'A'.
    IF sy-subrc = 0. scan_unit( EXPORTING source = source IMPORTING forms = forms ok = ok ). ENDIF.
    IF ok IS INITIAL. result-message = 'Unable to scan active source.'. RETURN. ENDIF.
    DATA(definitions) = forms.
    DELETE definitions WHERE form_name <> req-implementation_name OR evidence_kind = 'PERFORM_SITE'.
    IF definitions IS NOT INITIAL.
      IF lines( definitions ) <> 1 OR NOT line_exists( definitions[ evidence_kind = 'FORM_DEFINITION' ] ).
        result-message = 'No unique complete FORM definition in this physical source.'. RETURN.
      ENDIF.
      site = definitions[ 1 ].
      site-program = program.
      site-read_source_args-object_type = COND #( WHEN owner-subc = 'I' THEN 'INCL' ELSE 'PROG' ).
    ELSE.
      main = program.
      IF owner-subc = 'I'.
        IF NOT line_exists( forms[ form_name = req-implementation_name evidence_kind = 'PERFORM_SITE' unresolved_reason = '' ] ).
          result-message = 'Supply the definition source or an Include with a static local PERFORM of the exact USEREXIT_ name.'. RETURN.
        ENDIF.
        LOOP AT forms TRANSPORTING NO FIELDS WHERE form_name = req-implementation_name AND evidence_kind = 'PERFORM_SITE'
          AND unresolved_reason IS NOT INITIAL.
          result-message = 'The caller also contains an external or unresolved PERFORM of that name. Supply the physical definition source.'.
          RETURN.
        ENDLOOP.
        main = include_master( program ).
      ENDIF.
      DATA(compiler) = active_form_compiler( main ).
      site = compiled_form( compiler = compiler main = main package_filter = req-package_name requested_form = req-implementation_name ).
      IF site IS INITIAL.
        result-message = 'Could not verify a unique active FORM in the same program within the requested scope. Supply its physical definition source.'. RETURN.
      ENDIF.
    ENDIF.
    DATA(item) = target( kind = site-read_source_args-object_type name = site-program role = 'FORM_DEFINITION'
                         origin = site-program row = site-read_source_args-start_line verified = 'YES' ).
    item-read_source_args-start_line = site-read_source_args-start_line.
    item-read_source_args-end_line = site-end_line.
    APPEND item TO result-source_targets.
    result-status = 'OK'.
  ENDMETHOD.

  METHOD link_options.
    TYPES: BEGIN OF ty_row, full_name TYPE string, enhname TYPE enhname, id TYPE i, programname TYPE progname, END OF ty_row,
           BEGIN OF ty_spot, name TYPE enhspotname, defs TYPE enh_hook_def_ext_it,
             rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY, capped TYPE abap_bool, END OF ty_spot.
    DATA: spots TYPE HASHED TABLE OF ty_spot WITH UNIQUE KEY name, tool TYPE REF TO cl_enh_tool_hook_def,
          segments TYPE string_table, master TYPE progname, member TYPE progname, matched TYPE abap_bool, partial TYPE abap_bool.
    LOOP AT options ASSIGNING FIELD-SYMBOL(<opt>).
      CLEAR partial.
      LOOP AT <opt>-spots INTO DATA(s).
        READ TABLE spots WITH TABLE KEY name = s ASSIGNING FIELD-SYMBOL(<spot>).
        IF sy-subrc <> 0.
          INSERT VALUE #( name = s ) INTO TABLE spots ASSIGNING <spot>.
          IF can_display( kind = 'ENHS' name = s ) = abap_true.
            TRY.
                tool ?= cl_enh_factory=>get_enhancement_spot( spot_name = <spot>-name run_dark = 'X' ).
                <spot>-defs = tool->get_hook_defs( version = 'A' ).
              CATCH cx_root. CLEAR <spot>-defs.
            ENDTRY.
            " 实现索引的 PROGRAMNAME 可以是生成程序，通过活动 ENHO 与 ENHS 的关系查候选。
            IF <spot>-defs IS NOT INITIAL.
              SELECT i~full_name i~enhname i~id i~programname FROM enhobj AS o INNER JOIN d010enh AS i
                ON i~enhname = o~enhname AND i~version = o~version INTO TABLE <spot>-rows UP TO 501 ROWS
                WHERE o~obj_type = 'ENHS' AND o~obj_name = <spot>-name AND o~version = 'A' AND i~enhinclude <> space
                ORDER BY i~programname i~enhname i~id i~is_enh.
              IF lines( <spot>-rows ) > 500. DELETE <spot>-rows INDEX 501. <spot>-capped = abap_true. ENDIF.
            ENDIF.
          ENDIF.
        ENDIF.
        CLEAR matched.
        LOOP AT <spot>-defs INTO DATA(def).
          SPLIT def-full_name AT '\' INTO TABLE segments.
          CHECK line_exists( segments[ table_line = |EX:{ <opt>-name }| ] ).
          " INCLUDE BOUND 的定义直接指定宿主；其他定义须核对主程序和实际扫描的 Include。
          CLEAR master.
          IF NOT line_exists( segments[ table_line = |IC:{ <opt>-host }| ] ).
            IF line_exists( segments[ table_line = |PR:{ <opt>-host }| ] ).
              master = <opt>-host.
            ELSE.
              CLEAR master.
              LOOP AT segments INTO DATA(seg) WHERE table_line CP 'PR:*'. master = seg+3. EXIT. ENDLOOP.
              CHECK master IS NOT INITIAL.
              DATA(lookup_master) = master.
              SELECT SINGLE include FROM d010inc INTO member WHERE master = lookup_master AND include = <opt>-host.
              CHECK sy-subrc = 0.
            ENDIF.
          ENDIF.
          matched = abap_true.
          " 相同路径可能同时出现在原宿主和生成程序；只认实际声明宿主上的实现。
          DATA(impl_key) = def-full_name && '\EI'.
          LOOP AT <spot>-rows INTO DATA(row) WHERE full_name = def-full_name OR full_name = impl_key.
            IF row-programname <> <opt>-host AND row-programname <> master.
              CHECK line_exists( segments[ table_line = |IC:{ <opt>-host }| ] ).
              SELECT SINGLE include FROM d010inc INTO member WHERE master = row-programname AND include = <opt>-host.
              CHECK sy-subrc = 0.
            ENDIF.
            CHECK can_display( kind = 'ENHO' name = row-enhname ) = abap_true.
            IF NOT line_exists( <opt>-implementations[ name = row-enhname block_id = row-id ] ).
              APPEND VALUE #( name = row-enhname block_id = row-id ) TO <opt>-implementations.
            ENDIF.
          ENDLOOP.
        ENDLOOP.
        IF matched IS INITIAL OR <spot>-capped = abap_true. partial = abap_true. ENDIF.
      ENDLOOP.
      <opt>-attachments_complete = boolc( partial IS INITIAL AND <opt>-spots IS NOT INITIAL ).
      IF <opt>-implementations IS NOT INITIAL. <opt>-attachment_status = 'ATTACHED'.
      ELSEIF <opt>-attachments_complete = abap_true. <opt>-attachment_status = 'NO_VISIBLE_ACTIVE_IMPLEMENTATION'.
      ELSE. <opt>-attachment_status = 'UNKNOWN'. ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD collect_hooks.
    TYPES: BEGIN OF ty_link, programname TYPE progname, enhname TYPE enhname, at_entry TYPE abap_bool, customer_name TYPE abap_bool, END OF ty_link.
    DATA: links TYPE STANDARD TABLE OF ty_link WITH EMPTY KEY, selected TYPE RANGE OF progname, site TYPE ty_site, found TYPE ty_found.
    FIELD-SYMBOLS <found> TYPE ty_found.
    CHECK hosts IS NOT INITIAL.
    " 仅查询已核过包、权限及活动源码的宿主，按优先级分批取索引。
    LOOP AT hosts INTO DATA(host).
      APPEND VALUE #( sign = 'I' option = 'EQ' low = host ) TO selected.
    ENDLOOP.
    DATA: host_filter LIKE selected, name_filter TYPE RANGE OF enhname, remaining TYPE i.
    READ TABLE hosts INDEX 1 INTO DATA(root).
    " 优先级在数据库限行前生效：入口客户、入口其他、子 Include 客户、子 Include 其他。
    DO 4 TIMES.
      DATA(bucket) = sy-index.
      IF bucket <= 2.
        host_filter = VALUE #( ( sign = 'I' option = 'EQ' low = root ) ).
      ELSE.
        host_filter = selected.
        DELETE host_filter WHERE low = root.
        IF host_filter IS INITIAL. EXIT. ENDIF.
      ENDIF.
      DATA sign TYPE ddsign.
      sign = 'I'.
      IF bucket = 2 OR bucket = 4. sign = 'E'. ENDIF.
      name_filter = VALUE #( ( sign = sign option = 'CP' low = 'Z*' ) ( sign = sign option = 'CP' low = 'Y*' ) ).
      remaining = 501 - lines( links ).
      IF remaining <= 0. EXIT. ENDIF.
      SELECT DISTINCT programname enhname FROM d010enh APPENDING CORRESPONDING FIELDS OF TABLE links UP TO remaining ROWS
        WHERE programname IN host_filter AND enhname IN name_filter AND version = 'A' AND enhname <> space AND enhinclude <> space
        ORDER BY programname enhname.
    ENDDO.
    result-index_candidates = lines( links ).
    DATA(capped) = boolc( lines( links ) > 500 ).
    IF capped = abap_true. DELETE links INDEX 501. ENDIF.
    READ TABLE hosts INDEX 1 INTO DATA(entry).
    LOOP AT links ASSIGNING FIELD-SYMBOL(<link>).
      <link>-at_entry = boolc( <link>-programname = entry ).
      <link>-customer_name = boolc( <link>-enhname CP 'Z*' OR <link>-enhname CP 'Y*' ).
    ENDLOOP.
    " 在本次实际取到的索引中优先入口宿主、同宿主优先常规客户命名；命名仅影响排序。
    SORT links BY at_entry DESCENDING customer_name DESCENDING programname enhname.
    LOOP AT links INTO DATA(link).
      READ TABLE result-matches ASSIGNING <found> WITH KEY info_args-object_type = 'SOURCE_ENHANCEMENT'
                                                          info_args-object_name = link-enhname.
      IF sy-subrc <> 0.
        IF can_display( kind = 'ENHO' name = link-enhname ) = abap_false. CONTINUE. ENDIF.
        IF lines( result-matches ) >= limit. result-stop_reason = 'MAX_RESULTS'. RETURN. ENDIF.
        IF evidence_count >= 500. result-stop_reason = 'MAX_EVIDENCE'. RETURN. ENDIF.
        CLEAR found.
        found-info_args-object_type = 'SOURCE_ENHANCEMENT'.
        found-info_args-object_name = link-enhname.
        SELECT SINGLE devclass FROM tadir INTO found-definition_package
          WHERE pgmid = 'R3TR' AND object = 'ENHO' AND obj_name = link-enhname.
        APPEND found TO result-matches ASSIGNING <found>.
      ENDIF.
      IF evidence_count >= 500. result-stop_reason = 'MAX_EVIDENCE'. RETURN. ENDIF.
      CLEAR site.
      site-evidence_kind = 'ACTIVE_HOST_INDEX'.
      site-object_type = 'SOURCE_ENHANCEMENT'.
      site-program = link-programname.
      site-source_package = result-effective_package.
      " 索引证据表示已挂载；宿主的物理行号只能由独立证据确定。
      APPEND site TO <found>-sites.
      ADD 1 TO evidence_count.
    ENDLOOP.
    IF capped = abap_true. result-stop_reason = 'HOOK_INDEX_LIMIT'. ENDIF.
  ENDMETHOD.

  METHOD source_hooks.
    zcl_ai_enh_framework=>read_blocks( EXPORTING name = name IMPORTING blocks = result-blocks error = result-message ).
    CHECK result-message IS INITIAL.
    result-status = 'OK'.
    LOOP AT result-blocks INTO DATA(block) WHERE mapping_status = 'VERIFIED'.
      DATA(item) = target( kind = 'INCL' name = block-physical_include role = 'SOURCE_ENHANCEMENT_BODY'
                           origin = block-physical_include row = block-first_line verified = 'YES' ).
      item-block_id = block-id.
      item-read_source_args-start_line = block-first_line.
      item-read_source_args-end_line = block-last_line.
      APPEND item TO result-source_targets.
    ENDLOOP.
  ENDMETHOD.

  METHOD find_enhancement.
    DATA: req TYPE ty_find_input, root TYPE progname, current TYPE progname, owner TYPE ty_owner,
          hosts TYPE ty_programs, queue TYPE ty_programs, visited TYPE HASHED TABLE OF progname WITH UNIQUE KEY table_line,
          cursor TYPE i VALUE 1, source TYPE string_table, calls TYPE ty_calls, children TYPE ty_include_edges,
          ok TYPE abap_bool, evidence_count TYPE i, forms TYPE ty_sites, options TYPE ty_options,
          option_limit TYPE abap_bool, hook_run TYPE abap_bool, scan_stop TYPE string.
    DATA anchor_definitions TYPE ty_sites.
    DATA: tran TYPE tstc, caller TYPE progname, tcode_name TYPE tcode, tran_kind TYPE string,
          started TYPE i, finished TYPE i.
    GET RUN TIME FIELD started.
    req = input.
    TRANSLATE: req-anchor_type TO UPPER CASE, req-anchor_name TO UPPER CASE, req-package_name TO UPPER CASE.
    CONDENSE: req-anchor_type, req-anchor_name, req-package_name.
    root = req-anchor_name.
    result-status = 'ERROR'.
    DATA(entry_only) = COND abap_bool( WHEN req-anchor_type = 'TCODE_ENTRY' THEN abap_true ).
    IF entry_only = abap_true. req-anchor_type = 'TCODE'. ENDIF.
    IF ( req-anchor_type <> 'PROG' AND req-anchor_type <> 'INCL' AND req-anchor_type <> 'TCODE' AND req-anchor_type <> 'ENHS' ) OR root IS INITIAL OR root <> req-anchor_name
       OR req-anchor_name CA ' *?%' OR req-package_name CA ' *?%' OR strlen( req-package_name ) > 30.
      result-message = 'Use an exact ENHS, TCODE, PROG or INCL anchor and an exact package or empty string.'.
      RETURN.
    ENDIF.
    IF req-source_line < 0 OR ( req-source_line > 0 AND req-anchor_type <> 'INCL' AND req-anchor_type <> 'PROG' ).
      result-message = 'source_line requires a positive physical line of a PROG or INCL anchor, or 0 for unscoped discovery.'.
      RETURN.
    ENDIF.
    IF req-max_results = 0. req-max_results = 20. ENDIF.
    IF req-max_results < 1 OR req-max_results > 50.
      result-message = 'max_results must be 1 to 50 (0 selects 20).'.
      RETURN.
    ENDIF.
    IF req-anchor_type = 'ENHS'.
      find_spot( EXPORTING name = req-anchor_name package = req-package_name limit = req-max_results CHANGING result = result ).
      GET RUN TIME FIELD finished.
      result-elapsed_ms = ( finished - started ) DIV 1000.
      RETURN.
    ENDIF.
    IF req-anchor_type = 'TCODE'.
      tcode_name = req-anchor_name.
      IF tcode_name <> req-anchor_name OR can_display( kind = 'TRAN' name = tcode_name ) = abap_false.
        result-message = 'Transaction unavailable or display access denied.'.
        RETURN.
      ENDIF.
      SELECT SINGLE * FROM tstc INTO tran WHERE tcode = tcode_name.
      IF sy-subrc <> 0.
        result-message = 'Transaction entry not found.'.
        RETURN.
      ENDIF.
      " SE93 的普通对话和报表入口；04 是附加权限检查位。对其他类型不猜测启动程序。
      CASE tran-cinfo.
        WHEN '00' OR '04'. tran_kind = 'DIALOG'.
        WHEN '80' OR '84'. tran_kind = 'REPORT'.
        WHEN OTHERS.
          result-message = 'Unsupported transaction type. V1 supports direct dialog and report transactions.'.
          RETURN.
      ENDCASE.
      root = tran-pgmna.
      req-anchor_type = 'PROG'.
    ENDIF.
    owner = source_owner( root ).
    IF owner-package IS INITIAL OR can_display( kind = owner-kind name = owner-name ) = abap_false
       OR may_scan_program( root ) = abap_false.
      result-message = 'Anchor unavailable, ownership unresolved, or display access denied.'.
      RETURN.
    ENDIF.
    IF ( req-anchor_type = 'INCL' AND owner-subc <> 'I' ) OR ( req-anchor_type = 'PROG' AND owner-subc = 'I' ).
      result-message = 'Anchor type does not match the source object.'.
      RETURN.
    ENDIF.
    IF req-package_name IS NOT INITIAL AND req-package_name <> owner-package.
      result-message = 'Anchor is outside the requested package.'.
      RETURN.
    ENDIF.
    result-effective_package = owner-package.
    result-transaction_code = tcode_name.
    result-transaction_kind = tran_kind.
    result-entry_screen = tran-dypno.
    IF tcode_name IS NOT INITIAL.
      SELECT SINGLE ttext FROM tstct INTO result-transaction_text WHERE sprsl = sy-langu AND tcode = tcode_name.
    ENDIF.
    IF req-anchor_type = 'PROG'.
      result-entry_program = root.
      caller = root.
    ELSE.
      result-entry_include = root.
    ENDIF.
    IF entry_only = abap_true.
      result-status = 'OK'.
      result-complete = abap_true.
      APPEND VALUE #( category = 'TRANSACTION_ENTRY' state = 'COMPLETE' returned = 1 ) TO result-coverage.
      GET RUN TIME FIELD finished.
      result-elapsed_ms = ( finished - started ) DIV 1000.
      RETURN.
    ENDIF.
    INSERT root INTO TABLE visited.
    APPEND root TO queue.
    " 从活动源码中的直接 INCLUDE 建队列。INCL 只扫描自身；PROG 在入口的实际包内递归。
    WHILE cursor <= lines( queue ).
      READ TABLE queue INDEX cursor INTO current.
      ADD 1 TO cursor.
      IF current <> root.
        owner = source_owner( current ).
        IF owner-package IS INITIAL.
          ADD 1 TO result-unavailable_sources.
          CONTINUE.
        ENDIF.
        IF owner-subc <> 'I' OR owner-package <> result-effective_package
           OR can_display( kind = owner-kind name = owner-name ) = abap_false OR may_scan_program( current ) = abap_false.
          ADD 1 TO result-excluded_sources.
          CONTINUE.
        ENDIF.
      ENDIF.
      IF result-scanned_sources >= 800.
        result-stop_reason = 'MAX_SOURCES'.
        EXIT.
      ENDIF.
      READ REPORT current INTO source STATE 'A'.
      IF sy-subrc = 0.
        IF req-source_line > 0.
          locate_block( EXPORTING source = source source_line = req-source_line
            IMPORTING block_name = result-block_name block_start = result-block_start block_end = result-block_end
                      first_statement = result-block_first_statement last_statement = result-block_last_statement ).
          IF result-block_start = 0.
            result-message = 'The line must identify exactly one complete FORM, METHOD, FUNCTION or dialog MODULE in this active source.'.
            RETURN.
          ENDIF.
        ENDIF.
        scan_unit( EXPORTING source = source inspect_attributes = COND abap_bool( WHEN req-source_line > 0 THEN abap_true )
                   IMPORTING calls = calls children = children forms = forms options = options ok = ok ).
      ELSE.
        CLEAR ok.
      ENDIF.
      IF req-source_line > 0.
        " 同一物理源码中的定义可补证调用，块外定义不计入当前块的发现结果。
        LOOP AT forms INTO DATA(local_definition) WHERE evidence_kind <> 'PERFORM_SITE'.
          local_definition-program = current.
          APPEND local_definition TO anchor_definitions.
        ENDLOOP.
        " 同一物理行可能结束前一过程或开启后一过程，必须按语句范围筛选。
        DELETE calls WHERE statement_index < result-block_first_statement OR statement_index > result-block_last_statement.
        DELETE forms WHERE evidence_kind <> 'PERFORM_SITE' OR statement_index < result-block_first_statement OR statement_index > result-block_last_statement.
        DELETE options WHERE statement_index < result-block_first_statement OR statement_index > result-block_last_statement.
      ENDIF.
      IF ok IS INITIAL.
        IF current = root.
          result-message = 'Unable to read or scan the active anchor.'.
          RETURN.
        ENDIF.
        ADD 1 TO result-unavailable_sources.
        CONTINUE.
      ENDIF.
      LOOP AT options INTO DATA(opt).
        IF lines( result-options ) >= req-max_results. option_limit = abap_true. EXIT. ENDIF.
        opt-host = current.
        opt-original-object_type = 'PROG'.
        IF owner-subc = 'I'. opt-original-object_type = 'INCL'. ENDIF.
        opt-original-object_name = current. opt-original-max_lines = 80.
        APPEND opt TO result-options.
      ENDLOOP.
      APPEND current TO hosts.
      ADD 1 TO result-scanned_sources.
      DATA(attributes) = boolc( line_exists( calls[ attribute = abap_true ] ) ).
      IF req-anchor_type = 'INCL' AND calls IS NOT INITIAL.
        caller = include_master( current ).
      ENDIF.
      IF attributes = abap_true.
        link_attributes( EXPORTING program = current master = caller package = owner-package
                         IMPORTING limited = DATA(attribute_limit) CHANGING calls = calls ).
      ENDIF.
      collect_calls( EXPORTING calls = calls program = current master = caller owner = owner limit = req-max_results
                     CHANGING result = result evidence_count = evidence_count ).
      IF result-stop_reason IS INITIAL.
        collect_forms( EXPORTING forms = forms program = current owner = owner limit = req-max_results
                       CHANGING result = result evidence_count = evidence_count ).
      ENDIF.
      IF result-stop_reason IS NOT INITIAL. EXIT. ENDIF.
      IF req-anchor_type = 'PROG' AND req-source_line = 0.
        LOOP AT children INTO DATA(child).
          CHECK NOT line_exists( visited[ table_line = child-name ] ).
          " IF FOUND 指向尚未创建或只有非活动版本的 Include 时，活动程序不会包含它。
          IF child-optional = abap_true AND active_include_exists( child-name ) = abap_false. CONTINUE. ENDIF.
          INSERT child-name INTO TABLE visited.
          APPEND child-name TO queue.
        ENDLOOP.
      ENDIF.
    ENDWHILE.
    scan_stop = result-stop_reason.
    IF result-stop_reason IS INITIAL AND req-source_line = 0.
      hook_run = abap_true.
      collect_hooks( EXPORTING hosts = hosts limit = req-max_results CHANGING result = result evidence_count = evidence_count ).
    ENDIF.
    result-status = 'OK'.
    IF result-stop_reason IS INITIAL AND result-unavailable_sources > 0.
      result-stop_reason = 'SOURCES_UNAVAILABLE'.
    ENDIF.
    IF result-stop_reason IS INITIAL AND result-incomplete_forms > 0.
      result-stop_reason = 'INCOMPLETE_FORM'.
    ENDIF.
    link_options( CHANGING options = result-options ).
    DATA(source_state) = CONV string( 'COMPLETE' ).
    IF scan_stop IS NOT INITIAL OR result-unavailable_sources > 0. source_state = 'PARTIAL'. ENDIF.
    APPEND VALUE #( category = 'CLASSIC_BADI' state = source_state ) TO result-coverage.
    IF attribute_limit = abap_true.
      result-coverage[ category = 'CLASSIC_BADI' ]-state = 'PARTIAL'.
      IF result-stop_reason IS INITIAL. result-stop_reason = 'ATTRIBUTE_LOOKUP_LIMIT'. ENDIF.
    ENDIF.
    APPEND VALUE #( category = 'NEW_BADI' state = source_state ) TO result-coverage.
    APPEND VALUE #( category = 'CUSTOMER_EXIT' state = source_state ) TO result-coverage.
    APPEND VALUE #( category = 'USER_EXIT' state = source_state ) TO result-coverage.
    APPEND VALUE #( category = 'EXPLICIT_DECLARATIONS' state = source_state returned = lines( result-options ) definition_count = lines( result-options ) ) TO result-coverage.
    IF option_limit = abap_true.
      result-coverage[ category = 'EXPLICIT_DECLARATIONS' ]-state = 'LIMIT'.
      IF result-stop_reason IS INITIAL. result-stop_reason = 'OPTION_LIMIT'. ENDIF.
    ENDIF.
    DATA attachment_count TYPE i.
    DATA(attachment_state) = result-coverage[ category = 'EXPLICIT_DECLARATIONS' ]-state.
    LOOP AT result-options INTO DATA(declaration).
      attachment_count = attachment_count + lines( declaration-implementations ).
      IF declaration-attachments_complete IS INITIAL.
        IF attachment_state = 'COMPLETE'. attachment_state = 'PARTIAL'. ENDIF.
        IF result-stop_reason IS INITIAL. result-stop_reason = 'ATTACHMENTS_UNVERIFIED'. ENDIF.
      ENDIF.
      IF declaration-kind = 'ENHANCEMENT-SECTION' AND declaration-end_marker IS INITIAL.
        IF result-coverage[ category = 'EXPLICIT_DECLARATIONS' ]-state = 'COMPLETE'.
          result-coverage[ category = 'EXPLICIT_DECLARATIONS' ]-state = 'PARTIAL'.
        ENDIF.
        IF result-stop_reason IS INITIAL. result-stop_reason = 'SECTION_END_UNVERIFIED'. ENDIF.
      ENDIF.
    ENDLOOP.
    APPEND VALUE #( category = 'EXPLICIT_ATTACHMENTS' state = attachment_state returned = attachment_count ) TO result-coverage.
    DATA(index_state) = source_state.
    IF hook_run IS INITIAL. index_state = 'NOT_SCANNED'.
    ELSEIF result-stop_reason = 'MAX_RESULTS' OR result-stop_reason = 'MAX_EVIDENCE' OR result-stop_reason = 'HOOK_INDEX_LIMIT'.
      index_state = 'LIMIT'.
    ENDIF.
    APPEND VALUE #( category = 'ACTIVE_ENHO' state = index_state ) TO result-coverage.
    LOOP AT result-matches INTO DATA(match).
      DATA(category) = match-info_args-object_type.
      IF category = 'SOURCE_ENHANCEMENT'. category = 'ACTIVE_ENHO'. ENDIF.
      READ TABLE result-coverage WITH KEY category = category ASSIGNING FIELD-SYMBOL(<coverage>).
      CHECK sy-subrc = 0.
      ADD 1 TO <coverage>-returned.
      IF category <> 'ACTIVE_ENHO'. ADD 1 TO <coverage>-definition_count. ENDIF.
      IF category = 'CLASSIC_BADI' OR category = 'CUSTOMER_EXIT' OR category = 'NEW_BADI'.
        <coverage>-call_site_count = <coverage>-call_site_count + lines( match-sites ).
      ENDIF.
    ENDLOOP.
    LOOP AT result-unresolved_calls INTO DATA(call_site).
      READ TABLE result-coverage WITH KEY category = call_site-object_type ASSIGNING <coverage>.
      CHECK sy-subrc = 0.
      ADD 1 TO: <coverage>-returned, <coverage>-call_site_count, <coverage>-unresolved_call_count.
    ENDLOOP.
    link_performs( EXPORTING anchor = root single_include = boolc( req-anchor_type = 'INCL' )
                             scan_complete = boolc( source_state = 'COMPLETE' AND result-incomplete_forms = 0 )
                             anchor_children = children anchor_definitions = anchor_definitions
                             package_filter = req-package_name CHANGING result = result ).
    " 调用行仍保留；仅把没有经过主程序归属和活动源码验证的调用计为未解析。
    READ TABLE result-coverage WITH KEY category = 'USER_EXIT' ASSIGNING <coverage>.
    <coverage>-call_site_count = lines( result-perform_sites ).
    LOOP AT result-perform_sites TRANSPORTING NO FIELDS WHERE target_info_args-object_name IS INITIAL.
      ADD 1 TO <coverage>-unresolved_call_count.
    ENDLOOP.
    ADD <coverage>-call_site_count TO <coverage>-returned.
    IF result-incomplete_forms > 0. <coverage>-state = 'PARTIAL'. ENDIF.
    IF line_exists( result-perform_sites[ unresolved_reason = 'FORM_LOOKUP_LIMIT' ] ).
      <coverage>-state = 'LIMIT'. IF result-stop_reason IS INITIAL. result-stop_reason = 'FORM_LOOKUP_LIMIT'. ENDIF.
    ELSEIF line_exists( result-perform_sites[ unresolved_reason = 'FORM_SCOPE_INCOMPLETE' ] ).
      <coverage>-state = 'PARTIAL'. IF result-stop_reason IS INITIAL. result-stop_reason = 'FORM_SCOPE_INCOMPLETE'. ENDIF.
    ENDIF.
    result-complete = boolc( result-stop_reason IS INITIAL ).
    IF req-source_line > 0.
      block_evidence( EXPORTING source = source request = req CHANGING result = result ).
      IF result-block_facts_limited = abap_true.
        CLEAR result-complete.
        IF result-stop_reason IS INITIAL. result-stop_reason = 'BLOCK_FACT_LIMIT'. ENDIF.
      ENDIF.
    ENDIF.
    GET RUN TIME FIELD finished.
    result-elapsed_ms = ( finished - started ) DIV 1000.
  ENDMETHOD.

  METHOD statement_view.
    " SCAN 的列偏移从零起算。按语句截取，避免把同一行的其他调用或分支带入当前证据。
    view-statement_index = ordinal.
    view-line = first-row. view-start_column = first-col + 1.
    CHECK first-row > 0 AND stmt-trow >= first-row AND stmt-trow <= lines( source ).
    LOOP AT source INTO DATA(row) FROM first-row TO stmt-trow.
      DATA(i) = sy-tabix.
      DATA(off) = COND i( WHEN i = first-row THEN first-col ELSE 0 ).
      DATA(stop) = strlen( row ).
      IF i = stmt-trow. stop = nmin( val1 = stop val2 = stmt-tcol + 1 ). ENDIF.
      CHECK off >= 0 AND stop > off.
      DATA(part) = substring( val = row off = off len = stop - off ).
      IF i <> first-row.
        SHIFT part LEFT DELETING LEADING space.
        view-statement = view-statement && ` `.
      ENDIF.
      view-statement = view-statement && part.
      IF strlen( view-statement ) > 200.
        view-statement = substring( val = view-statement len = 200 ) && `…`.
        EXIT.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD block_evidence.
    DATA tokens TYPE ty_tokens.
    DATA statements TYPE STANDARD TABLE OF sstmnt WITH EMPTY KEY.
    " 序号取自同一物理源码的两次相同 SCAN。没有精确坐标时不按行猜测归属。
    DATA anchors TYPE HASHED TABLE OF ty_block_fact WITH UNIQUE KEY program statement_index line start_column.
    DATA(unit_name) = COND progname( WHEN result-entry_include IS INITIAL THEN result-entry_program ELSE result-entry_include ).
    DATA fact TYPE ty_block_fact.
    DATA macro TYPE abap_bool.
    DATA controls TYPE i.
    DATA previous_call TYPE i.
    DATA: loop_depth TYPE i, has_exit TYPE abap_bool.
    CLEAR result-block_bypasses.
    result-block_bypass_state = 'NOT_SCANNED'.
    TYPES: BEGIN OF ty_branch,
             kind TYPE string, opener TYPE ty_nearby_control, alternative TYPE ty_nearby_control,
             preceding TYPE STANDARD TABLE OF ty_nearby_control WITH EMPTY KEY, limited TYPE abap_bool,
           END OF ty_branch.
    DATA branches TYPE STANDARD TABLE OF ty_branch WITH EMPTY KEY.
    LOOP AT result-matches INTO DATA(match).
      LOOP AT match-sites INTO DATA(site) WHERE call_line > 0.
        DATA(name) = |{ match-info_args-object_name } { site-method_name }|.
        CONDENSE name.
        INSERT VALUE #( kind = match-info_args-object_type name = name line = site-call_line
          program = site-program statement_index = site-statement_index start_column = site-start_column ) INTO TABLE anchors.
      ENDLOOP.
    ENDLOOP.
    LOOP AT result-unresolved_calls INTO site WHERE call_line > 0.
      INSERT VALUE #( kind = 'UNRESOLVED_CALL' name = site-object_type line = site-call_line
        program = site-program statement_index = site-statement_index start_column = site-start_column ) INTO TABLE anchors.
    ENDLOOP.
    LOOP AT result-perform_sites INTO site.
      INSERT VALUE #( kind = 'USER_EXIT' name = site-form_name line = site-call_line
        program = site-program statement_index = site-statement_index start_column = site-start_column ) INTO TABLE anchors.
    ENDLOOP.
    LOOP AT result-options INTO DATA(option).
      INSERT VALUE #( kind = option-kind name = option-name line = option-original-start_line end_line = option-end_marker
        program = option-host statement_index = option-statement_index start_column = option-start_column ) INTO TABLE anchors.
    ENDLOOP.
    SCAN ABAP-SOURCE source TOKENS INTO tokens STATEMENTS INTO statements WITHOUT TRMAC.
    IF sy-subrc > 1. result-block_facts_limited = abap_true. RETURN. ENDIF.
    LOOP AT statements INTO DATA(stmt).
      DATA(ordinal) = sy-tabix.
      IF result-block_last_statement > 0 AND ordinal > result-block_last_statement. EXIT. ENDIF.
      CHECK ordinal >= result-block_first_statement.
      READ TABLE tokens INDEX stmt-from INTO DATA(first).
      CHECK sy-subrc = 0.
      IF first-row > result-block_end. EXIT. ENDIF.
      CHECK first-row >= result-block_start.
      IF first-str = 'DEFINE'. macro = abap_true. CONTINUE. ENDIF.
      IF first-str = 'END-OF-DEFINITION'. CLEAR macro. CONTINUE. ENDIF.
      CHECK macro = abap_false.
      " 仅用于判断是否值得取旁证。是否同一分支、是否跨越了调用由过程分析器判定。
      CASE first-str.
        WHEN 'DO' OR 'WHILE' OR 'LOOP'. ADD 1 TO loop_depth.
        WHEN 'ENDDO' OR 'ENDWHILE' OR 'ENDLOOP'.
          IF loop_depth > 0. SUBTRACT 1 FROM loop_depth. ENDIF.
        WHEN 'EXIT'.
          IF loop_depth > 0 AND stmt-from = stmt-to. has_exit = abap_true. ENDIF.
      ENDCASE.
      DATA(depth) = lines( branches ).
      CASE first-str.
        WHEN 'IF' OR 'CASE'.
          APPEND VALUE #( kind = first-str opener = statement_view( source = source first = first stmt = stmt ordinal = ordinal ) ) TO branches.
        WHEN 'WHEN' OR 'ELSE' OR 'ELSEIF'.
          DATA(container) = COND string( WHEN first-str = 'WHEN' THEN 'CASE' ELSE 'IF' ).
          IF depth > 0 AND branches[ depth ]-kind = container.
            ASSIGN branches[ depth ] TO FIELD-SYMBOL(<level>).
            " ELSEIF 和 ELSE 要求此前条件均不成立。保留先后次序，过长时标明缺口。
            IF container = 'IF' AND <level>-alternative-line > 0.
              IF lines( <level>-preceding ) < 4.
                APPEND <level>-alternative TO <level>-preceding.
              ELSE.
                <level>-limited = abap_true.
              ENDIF.
            ENDIF.
            <level>-alternative = statement_view( source = source first = first stmt = stmt ordinal = ordinal ).
            IF first-str = 'WHEN' AND stmt-to > stmt-from.
              DATA(when_idx) = stmt-from + 1.
              IF tokens[ when_idx ]-str = 'OTHERS'. <level>-limited = abap_true. ENDIF.
            ENDIF.
          ENDIF.
        WHEN 'ENDIF' OR 'ENDCASE'.
          container = COND string( WHEN first-str = 'ENDCASE' THEN 'CASE' ELSE 'IF' ).
          IF depth > 0 AND branches[ depth ]-kind = container. DELETE branches INDEX depth. ENDIF.
      ENDCASE.
      " 同一语句可能落在多个相交的回读窗口。保留各自的物理位置，超限要显式标记。
      IF first-str = 'EXIT' OR first-str = 'RETURN' OR first-str = 'RAISE' OR first-str = 'MESSAGE' OR first-str = 'LEAVE'.
        LOOP AT result-block_facts ASSIGNING FIELD-SYMBOL(<branch>) WHERE kind = 'AFTER_CALL_IF'.
          CHECK first-row <= <branch>-nearby_source-end_line.
          IF lines( <branch>-nearby_controls ) >= 12.
            result-block_facts_limited = abap_true. CONTINUE.
          ENDIF.
          APPEND statement_view( source = source first = first stmt = stmt ordinal = ordinal ) TO <branch>-nearby_controls.
        ENDLOOP.
      ENDIF.
      CLEAR fact.
      DATA(column) = first-col + 1.
      READ TABLE anchors WITH TABLE KEY program = unit_name statement_index = ordinal
        line = first-row start_column = column INTO fact.
      DATA(second_idx) = stmt-from + 1.
      IF fact-kind IS INITIAL.
        IF first-str = 'IF' AND previous_call > 0 AND first-row <= previous_call + 3.
          fact-kind = 'AFTER_CALL_IF'.
        ELSEIF first-str = 'CHECK' OR first-str = 'LEAVE' OR first-str = 'RETURN'.
          IF controls >= 12. result-block_facts_limited = abap_true. CONTINUE. ENDIF.
          ADD 1 TO controls.
          fact-kind = 'CONTROL'.
        ELSEIF ( first-str = 'COMMIT' OR first-str = 'ROLLBACK' ) AND stmt-from < stmt-to.
          IF tokens[ second_idx ]-str = 'WORK'. fact-kind = |{ first-str }_WORK|. ENDIF.
        ELSEIF first-str = 'CALL' AND stmt-to >= stmt-from + 5 AND tokens[ second_idx ]-str = 'FUNCTION'.
          DATA(target_idx) = second_idx + 1.
          DATA(in_idx) = target_idx + 1.
          DATA(update_idx) = in_idx + 1.
          DATA(task_idx) = update_idx + 1.
          IF tokens[ in_idx ]-str = 'IN' AND tokens[ update_idx ]-str = 'UPDATE' AND tokens[ task_idx ]-str = 'TASK'.
            fact-kind = 'UPDATE_TASK'.
            fact-name = tokens[ target_idx ]-str.
          ENDIF.
        ELSEIF first-str = 'CALL' AND stmt-to >= stmt-from + 2 AND tokens[ second_idx ]-str = 'METHOD'.
          DATA(method_idx) = second_idx + 1.
          DATA(method_ref) = tokens[ method_idx ]-str.
          FIND REGEX '^[A-Z_/][A-Z0-9_/]*=>[A-Z_][A-Z0-9_]*->[A-Z_][A-Z0-9_~/]*$' IN method_ref.
          IF sy-subrc = 0.
            fact-kind = 'STATIC_ATTRIBUTE_CALL'.
            fact-name = method_ref.
          ENDIF.
        ENDIF.
      ENDIF.
      CLEAR previous_call.
      CHECK fact-kind IS NOT INITIAL.
      IF lines( result-block_facts ) >= 80. result-block_facts_limited = abap_true. EXIT. ENDIF.
      fact-line = first-row.
      IF fact-end_line IS INITIAL. fact-end_line = stmt-trow. ENDIF.
      fact-program = unit_name. fact-statement_index = ordinal. fact-start_column = column.
      DATA(fragment) = statement_view( source = source first = first stmt = stmt ordinal = ordinal ).
      fact-statement = fragment-statement.
      IF fact-kind = 'AFTER_CALL_IF'.
        fact-nearby_source = VALUE #( object_type = COND #( WHEN result-entry_include IS INITIAL THEN 'PROG' ELSE 'INCL' )
          object_name = COND #( WHEN result-entry_include IS INITIAL THEN result-entry_program ELSE result-entry_include )
          start_line = first-row end_line = nmin( val1 = result-block_end val2 = first-row + 21 ) max_lines = 22 ).
      ENDIF.
      DATA direction TYPE string.
      DATA nesting TYPE i.
      CLEAR: direction, nesting.
      IF fact-kind = 'CLASSIC_BADI' OR fact-kind = 'NEW_BADI' OR fact-kind = 'CUSTOMER_EXIT'
         OR fact-kind = 'UNRESOLVED_CALL' OR fact-kind = 'UPDATE_TASK' OR fact-kind = 'STATIC_ATTRIBUTE_CALL'.
        DATA(idx) = second_idx.
        DATA(binding_end) = stmt-to.
        IF first-str <> 'CALL' AND tokens[ stmt-to ]-str = ')'.
          DATA(call_head) = stmt-from.
          IF stmt-from + 2 < stmt-to AND tokens[ second_idx ]-str = '='. call_head = stmt-from + 2. ENDIF.
          IF tokens[ call_head ]-str CS '->' AND tokens[ call_head ]-str CP '*('.
            idx = call_head + 1. binding_end = stmt-to - 1.
            direction = 'EXPORTING'.
          ENDIF.
        ENDIF.
        WHILE idx <= binding_end.
          DATA(token) = tokens[ idx ].
          IF token-str CA '()' AND token-str(1) <> '''' AND token-str(1) <> '`' AND token-str(1) <> '|'.
            FIND ALL OCCURRENCES OF '(' IN token-str MATCH COUNT DATA(open_count).
            FIND ALL OCCURRENCES OF ')' IN token-str MATCH COUNT DATA(close_count).
            nesting = nmax( val1 = 0 val2 = nesting + open_count - close_count ).
          ENDIF.
          IF nesting > 0. ADD 1 TO idx. CONTINUE. ENDIF.
          CASE token-str.
            WHEN 'EXPORTING' OR 'IMPORTING' OR 'CHANGING' OR 'TABLES' OR 'RECEIVING'. direction = token-str.
            WHEN 'EXCEPTIONS'. CLEAR direction.
            WHEN '='.
              IF direction IS NOT INITIAL AND idx > second_idx AND idx < binding_end.
                DATA(left_idx) = idx - 1.
                DATA(right_idx) = idx + 1.
                DATA(formal) = tokens[ left_idx ]-str.
                DATA(actual) = tokens[ right_idx ]-str.
                DATA(after_idx) = idx + 2.
                DATA(after2_idx) = idx + 3.
                IF after_idx > binding_end OR tokens[ after_idx ]-str = 'EXPORTING' OR tokens[ after_idx ]-str = 'IMPORTING'
                    OR tokens[ after_idx ]-str = 'CHANGING' OR tokens[ after_idx ]-str = 'TABLES' OR tokens[ after_idx ]-str = 'RECEIVING'
                    OR tokens[ after_idx ]-str = 'EXCEPTIONS' OR ( after2_idx <= binding_end AND tokens[ after2_idx ]-str = '=' ).
                  FIND REGEX '^[A-Z_][A-Z0-9_]*$' IN formal.
                  IF sy-subrc = 0.
                    FIND REGEX '^([A-Z_][A-Z0-9_-]*|<[A-Z_][A-Z0-9_]*>(-[A-Z_][A-Z0-9_-]*)?)(\[\])?$' IN actual.
                    IF sy-subrc = 0.
                      APPEND VALUE #( direction = direction formal = formal actual = actual line = token-row ) TO fact-bindings.
                    ENDIF.
                  ENDIF.
                ENDIF.
              ENDIF.
          ENDCASE.
          ADD 1 TO idx.
        ENDWHILE.
      ENDIF.
      IF fact-kind <> 'UPDATE_TASK' AND ( line_exists( fact-bindings[ direction = 'CHANGING' ] )
          OR line_exists( fact-bindings[ direction = 'IMPORTING' ] ) OR line_exists( fact-bindings[ direction = 'RECEIVING' ] ) ).
        previous_call = stmt-trow.
      ENDIF.
      IF fact-kind = 'STATIC_ATTRIBUTE_CALL' OR fact-kind = 'UPDATE_TASK' OR fact-kind = 'USER_EXIT'
          OR fact-kind = 'ENHANCEMENT-POINT' OR fact-kind = 'ENHANCEMENT-SECTION'
          OR fact-kind = 'CLASSIC_BADI' OR fact-kind = 'NEW_BADI' OR fact-kind = 'CUSTOMER_EXIT' OR fact-kind = 'UNRESOLVED_CALL'.
        DATA(begin) = nmax( val1 = 1 val2 = lines( branches ) - 5 ).
        IF begin > 1. fact-branch_limited = abap_true. ENDIF.
        LOOP AT branches INTO DATA(branch) FROM begin.
          IF branch-limited = abap_true. fact-branch_limited = abap_true. ENDIF.
          IF branch-opener-line > 0. APPEND branch-opener TO fact-branch_path. ENDIF.
          APPEND LINES OF branch-preceding TO fact-branch_path.
          IF branch-alternative-line > 0. APPEND branch-alternative TO fact-branch_path. ENDIF.
        ENDLOOP.
        IF fact-branch_limited = abap_true. result-block_facts_limited = abap_true. ENDIF.
      ENDIF.
      APPEND fact TO result-block_facts.
      IF fact-kind = 'STATIC_ATTRIBUTE_CALL'.
        " 类属性的声明可能在另一个 Include。未核实声明前只报告调用点，不能判定为已解析的增强。
        CLEAR result-complete.
        IF result-stop_reason IS INITIAL. result-stop_reason = 'ATTRIBUTE_TYPE_UNVERIFIED'. ENDIF.
        LOOP AT result-coverage ASSIGNING FIELD-SYMBOL(<cov>) WHERE category = 'CLASSIC_BADI' AND state = 'COMPLETE'.
          <cov>-state = 'PARTIAL'.
        ENDLOOP.
        IF lines( result-unresolved_calls ) >= 500. result-block_facts_limited = abap_true. CONTINUE. ENDIF.
        DATA(host) = COND progname( WHEN result-entry_include IS INITIAL THEN result-entry_program ELSE result-entry_include ).
        SPLIT fact-name AT '->' INTO DATA(handle) DATA(method).
        APPEND VALUE #( object_type = fact-kind evidence_kind = 'CALL_SITE' program = host source_package = result-effective_package
          statement_index = ordinal start_column = column
          handle_name = handle method_name = method call_line = fact-line end_line = fact-end_line unresolved_reason = 'ATTRIBUTE_TYPE_UNVERIFIED'
          read_source_args = VALUE #( object_type = COND #( WHEN result-entry_include IS INITIAL THEN 'PROG' ELSE 'INCL' )
            object_name = host start_line = fact-line end_line = fact-end_line max_lines = 80 ) ) TO result-unresolved_calls.
      ENDIF.
    ENDLOOP.
    CHECK request-source_line > 0.
    " FORM 名称跨文件解析未完成不妨碍核对当前已读块中的 EXIT。不补查外部定义或放宽原搜索范围。
    IF result-block_facts_limited = abap_true
       OR ( result-stop_reason IS NOT INITIAL AND result-stop_reason <> 'FORM_LOOKUP_LIMIT' )
       OR lines( tokens ) > 80000 OR result-block_end - result-block_start > 12000.
      result-block_bypass_state = 'SCOPE_LIMITED'.
    ELSEIF has_exit = abap_true.
      block_exits( EXPORTING request = request tokens = tokens CHANGING result = result ).
    ELSE.
      result-block_bypass_state = 'NO_EXPLICIT_LOOP_EXIT'.
    ENDIF.
  ENDMETHOD.

  METHOD block_exits.
    " 同一份物理源码与同一过程，至多一次只读静态分析，不沿调用跨对象。
    " 旁证最多六条，独立于事件分页和增强覆盖度，只描述 EXIT 若执行可能跳过的调用。
    CHECK result-status = 'OK' AND result-effective_package IS NOT INITIAL
      AND request-source_line BETWEEN result-block_start AND result-block_end AND request-max_results > 0.
    DATA(host) = COND progname( WHEN request-anchor_type = 'INCL' THEN result-entry_include ELSE result-entry_program ).
    CHECK ( request-anchor_type = 'INCL' OR request-anchor_type = 'PROG' )
      AND host IS NOT INITIAL AND host = request-anchor_name
      AND ( request-package_name IS INITIAL OR request-package_name = result-effective_package ).
    result-block_bypass_state = 'TRACE_UNAVAILABLE'.
    TRY.
        DATA(reader) = NEW zcl_ai_code_trace( ).
        DATA(path) = reader->trace( input = VALUE #( object_type = request-anchor_type object_name = host
          package_name = result-effective_package anchor_line = request-source_line max_results = 1 ) flow = abap_false ).
      CATCH cx_root.
        RETURN.
    ENDTRY.
    CHECK path-status = 'OK' AND path-basis = 'STATIC_ACTIVE_PROCEDURE'.
    result-block_bypass_state = 'SCOPE_MISMATCH'.
    CHECK path-physical_include = host AND path-package_name = result-effective_package AND
      path-first_line = result-block_start AND path-last_line = result-block_end.
    DATA(scope) = path-scope_type.
    DATA(id) = path-scope_name.
    CASE scope.
      WHEN 'METH' OR 'LOCAL_METH'.
        SPLIT path-scope_name AT '=>' INTO DATA(cls) id.
        CHECK cls IS NOT INITIAL AND id IS NOT INITIAL.
        scope = 'METHOD'.
      WHEN 'FUNC'. scope = 'FUNCTION'.
    ENDCASE.
    CHECK result-block_name = |{ scope } { id }|.
    result-block_bypass_state = 'NO_STATIC_MATCH'.
    IF line_exists( path-issues[ table_line = 'UNBALANCED_CONTROL_CONTEXT' ] ).
      result-block_bypass_state = 'UNBALANCED_CONTEXT'. RETURN.
    ENDIF.
    DATA(cap) = nmin( val1 = 6 val2 = request-max_results ).
    LOOP AT path-bypasses INTO DATA(edge) TO cap.
      CHECK edge-opening > result-block_start AND edge-opening < edge-departure
        AND edge-departure < edge-skipped AND edge-skipped < edge-closing AND edge-closing < result-block_end
        AND edge-target IS NOT INITIAL.
      " 回到本次增强扫描的词元，逐一核对循环、退出、被跳过的静态调用和循环末尾。
      READ TABLE tokens WITH KEY row = edge-opening INTO DATA(opening).
      CHECK sy-subrc = 0 AND ( opening-str = 'DO' OR opening-str = 'LOOP' OR opening-str = 'WHILE' )
        AND edge-closer = |END{ opening-str }|.
      READ TABLE tokens WITH KEY row = edge-departure INTO DATA(departure).
      CHECK sy-subrc = 0 AND departure-str = 'EXIT'.
      READ TABLE tokens WITH KEY row = edge-closing INTO DATA(closing).
      CHECK sy-subrc = 0 AND closing-str = edge-closer.
      READ TABLE tokens WITH KEY row = edge-skipped INTO DATA(call).
      CHECK sy-subrc = 0.
      DATA(pos) = sy-tabix + 1.
      CHECK pos <= lines( tokens ).
      DATA(operand) = tokens[ pos ]-str.
      IF call-str = 'PERFORM'.
        CHECK operand = edge-target.
      ELSEIF call-str = 'CALL'.
        ADD 1 TO pos. CHECK pos <= lines( tokens ).
        CHECK ( operand = 'METHOD' AND tokens[ pos ]-str = edge-target )
           OR ( operand = 'FUNCTION' AND tokens[ pos ]-str = |'{ edge-target }'| ).
      ELSE.
        CONTINUE.
      ENDIF.
      APPEND edge TO result-block_bypasses.
    ENDLOOP.
    IF lines( path-bypasses ) >= 6 OR lines( path-bypasses ) <> lines( result-block_bypasses )
        OR result-complete = abap_false OR path-facts_partial = abap_true OR path-issues IS NOT INITIAL.
      result-block_bypass_state = 'STATIC_PARTIAL'.
    ELSEIF result-block_bypasses IS NOT INITIAL.
      result-block_bypass_state = 'STATIC_CANDIDATES'.
    ENDIF.
  ENDMETHOD.

  METHOD locate_block.
    DATA tokens TYPE ty_tokens.
    DATA statements TYPE STANDARD TABLE OF sstmnt WITH EMPTY KEY.
    DATA: opened_at TYPE i, closing TYPE string, name TYPE string, macro TYPE abap_bool.
    DATA opening TYPE i.
    CLEAR: block_name, block_start, block_end, first_statement, last_statement.
    CHECK source_line > 0 AND source_line <= lines( source ).
    SCAN ABAP-SOURCE source TOKENS INTO tokens STATEMENTS INTO statements WITHOUT TRMAC.
    CHECK sy-subrc <= 1.
    LOOP AT statements INTO DATA(statement).
      DATA(ordinal) = sy-tabix.
      READ TABLE tokens INDEX statement-from INTO DATA(first).
      CHECK sy-subrc = 0.
      IF first-row > source_line AND opened_at = 0. EXIT. ENDIF.
      IF first-str = 'DEFINE'. macro = abap_true. CONTINUE. ENDIF.
      IF first-str = 'END-OF-DEFINITION'. CLEAR macro. CONTINUE. ENDIF.
      CHECK macro = abap_false.
      IF first-str = closing AND opened_at > 0.
        IF source_line BETWEEN opened_at AND statement-trow.
          " 输入只有行号。同一行落入两个完整过程时不任意选其一。
          IF first_statement > 0.
            CLEAR: block_name, block_start, block_end, first_statement, last_statement.
            RETURN.
          ENDIF.
          block_name = name.
          block_start = opened_at.
          block_end = statement-trow.
          first_statement = opening.
          last_statement = ordinal.
        ENDIF.
        CLEAR: opened_at, name, closing.
      ELSEIF first-str = 'FORM' OR first-str = 'FUNCTION' OR first-str = 'METHOD' OR first-str = 'MODULE'.
        CLEAR: opened_at, name, closing.
        IF first-row > source_line OR statement-to <= statement-from. CONTINUE. ENDIF.
        DATA(next) = statement-from + 1.
        DATA(identifier) = tokens[ next ]-str.
        IF first-str = 'FORM' AND next < statement-to.
          ADD 1 TO next.
          IF tokens[ next ]-str = 'DEFINITION'. CONTINUE. ENDIF.
        ENDIF.
        opened_at = first-row. opening = ordinal.
        name = |{ first-str } { identifier }|.
        closing = |END{ first-str }|.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD may_scan_program.
    " 扫描行号、声明和调用点，与 READ_SOURCE 读取同一份物理源码共用授权判断。
    allowed = zcl_ai_repository=>may_read_program( program ).
  ENDMETHOD.

  METHOD can_display.
    DATA package TYPE devclass.
    DATA object_name TYPE tadir-obj_name.
    object_name = name.
    SELECT SINGLE devclass FROM tadir INTO package
      WHERE pgmid = 'R3TR' AND object = kind AND obj_name = object_name.
    IF sy-subrc <> 0 AND kind = 'FUGR'.
      " 出口函数组也可能以 FUGS / FUGX 登记；显示权限按函数组判断。
      SELECT SINGLE devclass FROM tadir INTO package WHERE pgmid = 'R3TR'
        AND ( object = 'FUGS' OR object = 'FUGX' ) AND obj_name = object_name.
    ENDIF.
    CHECK sy-subrc = 0 AND package IS NOT INITIAL.
    AUTHORITY-CHECK OBJECT 'S_DEVELOP' ID 'ACTVT' FIELD '03' ID 'OBJTYPE' FIELD kind
      ID 'OBJNAME' FIELD object_name ID 'DEVCLASS' FIELD package ID 'P_GROUP' DUMMY.
    allowed = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD target.
    item-role = role.
    item-read_source_args-object_type = kind.
    item-read_source_args-object_name = name.
    item-read_source_args-start_line = 1.
    item-read_source_args-max_lines = 80.
    item-origin_include = origin.
    item-physical_line = row.
    item-source_exists = verified.
    item-has_code = 'UNKNOWN'.
  ENDMETHOD.

  METHOD get_enhancement_info.
    DATA req TYPE ty_input.
    DATA obj TYPE tadir-object.
    DATA enh TYPE enhname.
    DATA def TYPE rsexscrn-exit_name.
    DATA imp TYPE rsexscrn-imp_name.
    DATA smod TYPE modsap-name.
    req = input.
    TRANSLATE: req-object_type TO UPPER CASE, req-object_name TO UPPER CASE,
               req-implementation_name TO UPPER CASE, req-package_name TO UPPER CASE.
    CONDENSE: req-object_type, req-object_name, req-implementation_name, req-package_name.
    result-object_type = req-object_type.
    result-object_name = req-object_name.
    result-runtime_status = 'UNKNOWN'.
    result-status = 'ERROR'.
    CASE req-object_type.
      WHEN 'NEW_BADI'.
        new_badi( EXPORTING req = req CHANGING result = result ).
        RETURN.
      WHEN 'USER_EXIT'.
        user_exit( EXPORTING req = req CHANGING result = result ).
        RETURN.
      WHEN 'CLASSIC_BADI'.
        obj = 'SXSD'.
        def = req-object_name.
        imp = req-implementation_name.
        IF def <> req-object_name OR imp <> req-implementation_name.
          result-message = 'Name exceeds repository field length.'.
          RETURN.
        ENDIF.
      WHEN 'CUSTOMER_EXIT'.
        obj = 'SMOD'.
        smod = req-object_name.
        IF smod <> req-object_name OR req-implementation_name IS NOT INITIAL.
          result-message = 'Use an exact SMOD name and an empty implementation_name.'.
          RETURN.
        ENDIF.
      WHEN 'SOURCE_ENHANCEMENT'.
        enh = req-object_name.
        obj = 'ENHO'.
        IF enh <> req-object_name OR req-implementation_name IS NOT INITIAL.
          result-message = 'Use an exact ENHO name and an empty implementation_name.'.
          RETURN.
        ENDIF.
      WHEN OTHERS.
        result-message = 'Use CLASSIC_BADI, NEW_BADI, CUSTOMER_EXIT, SOURCE_ENHANCEMENT or USER_EXIT.'.
        RETURN.
    ENDCASE.
    IF req-object_name IS INITIAL OR req-object_name CA ' *?%' OR req-implementation_name CA ' *?%'.
      result-message = 'Use exact repository names.'.
      RETURN.
    ENDIF.
    IF can_display( kind = obj name = req-object_name ) = abap_false.
      result-message = 'Definition unavailable or display access denied.'.
      RETURN.
    ENDIF.
    IF obj = 'ENHO'.
      source_hooks( EXPORTING name = enh CHANGING result = result ).
    ELSEIF obj = 'SXSD'.
      classic_badi( EXPORTING definition = def implementation = imp CHANGING result = result ).
    ELSE.
      customer_exit( EXPORTING definition = smod CHANGING result = result ).
    ENDIF.
  ENDMETHOD.

  METHOD find_spot.
    DATA: spot TYPE enhspotname, defs TYPE enh_badi_data_it, pkg TYPE devclass, found TYPE ty_found.
    spot = name.
    IF spot <> name OR can_display( kind = 'ENHS' name = spot ) = abap_false.
      result-message = 'Enhancement spot unavailable or display access denied.'. RETURN.
    ENDIF.
    SELECT SINGLE devclass FROM tadir INTO pkg WHERE pgmid = 'R3TR' AND object = 'ENHS' AND obj_name = spot.
    IF package IS NOT INITIAL AND package <> pkg. result-message = 'Spot outside requested package.'. RETURN. ENDIF.
    zcl_ai_enh_framework=>badi_definitions( EXPORTING spot = spot IMPORTING defs = defs error = result-message ).
    CHECK result-message IS INITIAL.
    result-effective_package = pkg.
    SORT defs BY badi_name.
    LOOP AT defs INTO DATA(def).
      IF lines( result-matches ) >= limit. result-stop_reason = 'MAX_RESULTS'. EXIT. ENDIF.
      CLEAR found.
      found-info_args-object_type = 'NEW_BADI'.
      found-info_args-object_name = def-badi_name.
      found-definition_package = pkg.
      APPEND VALUE #( object_type = 'NEW_BADI' evidence_kind = 'SPOT_MEMBER' source_package = pkg ) TO found-sites.
      APPEND found TO result-matches.
    ENDLOOP.
    result-status = 'OK'.
    result-complete = boolc( result-stop_reason IS INITIAL ).
    DATA(state) = CONV string( 'COMPLETE' ).
    IF result-complete IS INITIAL. state = 'LIMIT'. ENDIF.
    APPEND VALUE #( category = 'NEW_BADI' state = state returned = lines( result-matches ) definition_count = lines( result-matches ) ) TO result-coverage.
  ENDMETHOD.

  METHOD new_badi.
    DATA: name TYPE enhbadiid, impl_name TYPE badi_impl_name, spot TYPE enhspotname, defs TYPE enh_badi_data_it,
          detail TYPE enh_badi_impl_data, selected TYPE enhname, candidates TYPE STANDARD TABLE OF badiimpl_enh,
          entry TYPE ty_impl, method_names TYPE STANDARD TABLE OF seocpdname.
    name = req-object_name.
    impl_name = req-implementation_name.
    IF name IS INITIAL OR name <> req-object_name OR impl_name <> req-implementation_name
       OR req-object_name CA ' *?%' OR req-implementation_name CA ' *?%'.
      result-message = 'Use an exact BAdI definition and an exact implementation name or empty string.'. RETURN.
    ENDIF.
    SELECT SINGLE enhspotname FROM badi_spot INTO spot WHERE badi_name = name.
    IF sy-subrc <> 0 OR can_display( kind = 'ENHS' name = spot ) = abap_false.
      result-message = 'BAdI definition unavailable or access denied.'. RETURN.
    ENDIF.
    zcl_ai_enh_framework=>badi_definitions( EXPORTING spot = spot IMPORTING defs = defs error = result-message ).
    CHECK result-message IS INITIAL.
    READ TABLE defs WITH KEY badi_name = name INTO DATA(def).
    IF sy-subrc <> 0. result-message = 'Definition missing from active enhancement spot.'. RETURN. ENDIF.
    result-spot_name = spot.
    result-multiple_use = boolc( def-single_use IS INITIAL ).
    IF def-mig_from_badi IS NOT INITIAL AND can_display( kind = 'SXSD' name = def-mig_from_badi ) = abap_true.
      result-classic_definition = def-mig_from_badi.
    ENDIF.
    LOOP AT def-filters INTO DATA(filter). APPEND CONV string( filter-filter_name ) TO result-filter_names. ENDLOOP.
    IF result-filter_names IS INITIAL. result-filter_status = 'NOT_APPLICABLE'.
    ELSE. result-filter_status = 'DEFINITION_ONLY'. ENDIF.
    IF can_display( kind = 'INTF' name = def-interface_name ) = abap_true.
      result-interface_name = def-interface_name.
      SELECT cmpname FROM vseocompdf INTO TABLE method_names WHERE clsname = def-interface_name AND version = '1' AND cmptype = '1' ORDER BY cmpname.
      LOOP AT method_names INTO DATA(m). APPEND CONV string( m ) TO result-methods. ENDLOOP.
    ENDIF.
    IF impl_name IS INITIAL.
      SELECT * FROM badiimpl_enh INTO TABLE candidates WHERE badi_name = name AND spotname = spot ORDER BY badi_impl enhname.
    ELSE.
      SELECT * FROM badiimpl_enh INTO TABLE candidates WHERE badi_name = name AND spotname = spot AND badi_impl = impl_name ORDER BY enhname.
    ENDIF.
    LOOP AT candidates INTO DATA(candidate).
      CHECK can_display( kind = 'ENHO' name = candidate-enhname ) = abap_true.
      IF lines( result-implementations ) >= 100.
        result-implementations_truncated = abap_true.
        APPEND 'Implementation list limited to 100 visible entries.' TO result-notes. EXIT.
      ENDIF.
      entry-name = candidate-badi_impl.
      entry-enhancement = candidate-enhname.
      entry-active_status_source = 'BADIIMPL_ENH-ACTIVE'.
      CASE candidate-active.
        WHEN 'X'. entry-active_flag = 'ACTIVE'.
        WHEN space. entry-active_flag = 'INACTIVE'.
        WHEN OTHERS. entry-active_flag = 'UNKNOWN'.
      ENDCASE.
      APPEND entry TO result-implementations.
      selected = candidate-enhname.
    ENDLOOP.
    IF impl_name IS NOT INITIAL.
      IF lines( result-implementations ) <> 1.
        result-message = 'Implementation unavailable, ambiguous, or outside this definition.'. RETURN.
      ENDIF.
      zcl_ai_enh_framework=>badi_detail( EXPORTING enhancement = selected spot = spot definition = name implementation = impl_name
                                        IMPORTING detail = detail error = result-message ).
      CHECK result-message IS INITIAL.
      IF detail-mig_badi_impl IS NOT INITIAL AND can_display( kind = 'SXCI' name = detail-mig_badi_impl ) = abap_true.
        result-classic_implementation = detail-mig_badi_impl.
      ENDIF.
      IF result-filter_names IS NOT INITIAL.
        " 根、边和带类型的条件一起返回，保留原始比较关系和零值。
        IF lines( detail-filter_values ) > 100 OR lines( detail-filter_tree ) > 200 OR lines( detail-filter_root ) > 100.
          result-filter_status = 'FILTER_LIMIT'.
        ELSEIF detail-filter_values IS NOT INITIAL.
          result-filter_conditions = detail-filter_values.
          result-filter_tree = detail-filter_tree.
          result-filter_roots = detail-filter_root.
          result-filter_status = 'RECORDED_CONDITIONS'.
        ELSE.
          result-filter_status = 'NO_RECORDED_CONDITIONS'.
        ENDIF.
      ENDIF.
      DATA(names_to_map) = result-methods.
      badi_method_targets( EXPORTING impl_class = detail-impl_class method_names = names_to_map CHANGING result = result ).
    ENDIF.
    result-status = 'OK'.
  ENDMETHOD.

  METHOD badi_method_targets.
    DATA: includes TYPE seop_methods_w_include, key TYPE seocpdkey, physical TYPE program.
    CHECK impl_class IS NOT INITIAL AND can_display( kind = 'CLAS' name = impl_class ) = abap_true.
    result-implementation_class = impl_class.
    CHECK result-interface_name IS NOT INITIAL AND method_names IS NOT INITIAL.
    cl_oo_classname_service=>get_all_method_includes( EXPORTING clsname = impl_class RECEIVING result = includes EXCEPTIONS OTHERS = 1 ).
    IF sy-subrc <> 0. CLEAR includes. ENDIF.
    key-clsname = impl_class.
    LOOP AT method_names INTO DATA(method).
      key-cpdname = |{ result-interface_name }~{ method }|.
      READ TABLE includes WITH KEY cpdkey-clsname = impl_class cpdkey-cpdname = key-cpdname INTO DATA(mapping).
      IF sy-subrc = 0 AND mapping-incname IS NOT INITIAL.
        physical = mapping-incname.
      ELSE.
        " 常见情形只取一次类映射。缺少直接映射时用 READ_SOURCE 的活动版接口核实归属。
        CLEAR physical.
        CALL FUNCTION 'SEO_METHOD_GET_SOURCE' EXPORTING mtdkey = key state = 'A' with_enhancements = space
          IMPORTING incname = physical EXCEPTIONS error_message = 1 OTHERS = 2.
        CHECK sy-subrc = 0.
      ENDIF.
      CHECK physical IS NOT INITIAL AND may_scan_program( physical ) = abap_true.
      CHECK active_include_exists( physical ) = abap_true.
      DATA(qualified) = |{ impl_class }=>{ key-cpdname }|.
      DATA(link) = target( kind = 'METH' name = qualified role = 'IMPLEMENTATION_METHOD' origin = physical verified = 'YES' ).
      " 仅已核对的单项明细附带登记身份，活动源码存在不能证明执行。
      link-interface_name = result-interface_name. link-method_name = method.
      link-runtime_status = 'UNKNOWN'.
      IF lines( result-implementations ) = 1 AND result-implementations_truncated = abap_false.
        link-implementation_name = result-implementations[ 1 ]-name.
        link-active_flag = result-implementations[ 1 ]-active_flag.
      ENDIF.
      APPEND link TO result-source_targets.
    ENDLOOP.
  ENDMETHOD.

  METHOD classic_badi.
    DATA: badi TYPE badi_data, details TYPE impl_data, filter_obj TYPE REF TO cl_badi_flt_struct,
          methods TYPE seex_mtd_table, meth LIKE LINE OF methods, filters TYPE seex_filter_table,
          filter LIKE LINE OF filters, owner TYPE rsexscrn-exit_name,
          attr TYPE sxs_attr, impl_attr TYPE sxc_attr, impl TYPE ty_impl,
          names TYPE STANDARD TABLE OF sxc_exit-imp_name, name LIKE LINE OF names,
          method_names TYPE string_table.
    IF implementation IS NOT INITIAL.
      IF can_display( kind = 'SXCI' name = implementation ) = abap_false.
        result-message = 'Implementation unavailable or display access denied.'.
        RETURN.
      ENDIF.
      CALL FUNCTION 'SXV_EXIT_FOR_IMP' EXPORTING imp_name = implementation
        IMPORTING exit_name = owner TABLES filters = filters EXCEPTIONS OTHERS = 1.
      IF sy-subrc <> 0 OR owner <> definition.
        result-message = 'Implementation does not belong to the requested definition.'.
        RETURN.
      ENDIF.
    ENDIF.
    CALL FUNCTION 'SXO_BADI_READ' EXPORTING exit_name = definition
      IMPORTING badi = badi filter_obj = filter_obj TABLES methods = methods
      EXCEPTIONS error_message = 1 OTHERS = 2.
    IF sy-subrc <> 0.
      result-message = 'Unable to read the classic BAdI definition.'.
      RETURN.
    ENDIF.
    result-multiple_use = badi-mltp_use.
    result-filter_type = badi-flt_type.
    IF badi-flt_type IS INITIAL.
      result-filter_status = 'NOT_APPLICABLE'.
    ELSE.
      result-filter_status = 'UNKNOWN'.
    ENDIF.
    SELECT SINGLE * FROM sxs_attr INTO attr WHERE exit_name = definition.
    IF attr-mig_enhspotname IS NOT INITIAL AND can_display( kind = 'ENHS' name = attr-mig_enhspotname ) = abap_true.
      result-migration_spot = attr-mig_enhspotname.
      result-migration_badi = attr-mig_badi_name.
    ENDIF.
    IF can_display( kind = 'INTF' name = badi-inter_name ) = abap_true.
      result-interface_name = badi-inter_name.
      LOOP AT methods INTO meth.
        APPEND CONV string( meth-metho_name ) TO result-methods.
      ENDLOOP.
      SORT result-methods.
      DELETE ADJACENT DUPLICATES FROM result-methods.
    ENDIF.
    IF implementation IS INITIAL.
      SELECT DISTINCT imp_name FROM sxc_exit INTO TABLE names WHERE exit_name = definition ORDER BY imp_name.
    ELSE.
      APPEND implementation TO names.
    ENDIF.
    LOOP AT names INTO name.
      CHECK can_display( kind = 'SXCI' name = name ) = abap_true.
      CLEAR: impl, impl_attr.
      impl-name = name.
      SELECT SINGLE * FROM sxc_attr INTO impl_attr WHERE imp_name = name.
      IF sy-subrc = 0.
        impl-active_status_source = 'SXC_ATTR-ACTIVE'.
        CASE impl_attr-active.
          WHEN 'X'. impl-active_flag = 'ACTIVE'.
          WHEN space. impl-active_flag = 'INACTIVE'.
          WHEN OTHERS. impl-active_flag = 'UNKNOWN'.
        ENDCASE.
      ELSE.
        impl-active_flag = 'UNKNOWN'.
      ENDIF.
      APPEND impl TO result-implementations.
    ENDLOOP.
    IF implementation IS NOT INITIAL.
      IF filter_obj IS NOT BOUND.
        result-message = 'Definition returned no filter metadata object.'.
        RETURN.
      ENDIF.
      CALL FUNCTION 'SXO_IMPL_FOR_BADI_READ' EXPORTING imp_name = implementation exit_name = definition
        inter_name = badi-inter_name filter_obj = filter_obj no_create_filter_values_obj = 'X'
        IMPORTING impl = details CHANGING methods = methods EXCEPTIONS error_message = 1 OTHERS = 2.
      IF sy-subrc <> 0.
        result-message = 'Unable to read the requested BAdI implementation.'.
        RETURN.
      ENDIF.
      IF impl_attr-mig_enhname IS NOT INITIAL AND can_display( kind = 'ENHO' name = impl_attr-mig_enhname ) = abap_true.
        result-migration_implementation = impl_attr-mig_enhname.
      ENDIF.
      IF badi-flt_type IS NOT INITIAL AND filters IS NOT INITIAL.
        result-filter_status = 'RECORDED_VALUES'.
        LOOP AT filters INTO filter.
          APPEND CONV string( filter-flt_val ) TO result-filter_values.
        ENDLOOP.
      ENDIF.
      LOOP AT methods INTO meth WHERE imp_switch = 'ABAP'.
        APPEND CONV string( meth-metho_name ) TO method_names.
      ENDLOOP.
      badi_method_targets( EXPORTING impl_class = details-imp_class method_names = method_names CHANGING result = result ).
    ENDIF.
    result-status = 'OK'.
  ENDMETHOD.

  METHOD customer_exit.
    DATA projects TYPE STANDARD TABLE OF modact-name.
    DATA project TYPE ty_project.
    DATA components TYPE STANDARD TABLE OF ty_component.
    DATA func TYPE rs38l-name.
    SELECT DISTINCT name FROM modact INTO TABLE projects WHERE member = definition ORDER BY name.
    LOOP AT projects INTO project-name.
      CHECK can_display( kind = 'CMOD' name = project-name ) = abap_true.
      CLEAR project-status_raw.
      SELECT SINGLE status FROM modattr INTO project-status_raw WHERE name = project-name.
      IF sy-subrc = 0.
        project-status_source = 'MODATTR-STATUS'.
      ELSE.
        CLEAR project-status_source.
      ENDIF.
      APPEND project TO result-projects.
    ENDLOOP.
    SELECT typ member FROM modsap INTO TABLE components WHERE name = definition ORDER BY PRIMARY KEY.
    LOOP AT components INTO DATA(component) WHERE kind <> space.
      IF component-kind = 'E'.
        func = component-name.
        exit_source( EXPORTING func = func CHANGING result = result ).
      ENDIF.
      " 已授权的 SMOD 定义可展示原登记名；只有核实过的源码目标才进入 source_targets。
      IF component-kind <> 'E' OR line_exists( result-source_targets[ read_source_args-object_name = func ] ).
        APPEND component TO result-components.
      ENDIF.
    ENDLOOP.
    result-status = 'OK'.
  ENDMETHOD.

  METHOD exit_source.
    DATA: area TYPE enlfdir-area, inc TYPE rs38l-include, source TYPE string_table,
          tokens TYPE STANDARD TABLE OF stokes, statements TYPE STANDARD TABLE OF sstmnt,
          first TYPE stokes, second TYPE stokes, within_func TYPE abap_bool,
          repo TYPE REF TO zcl_ai_repository, subc TYPE trdir-subc, next_token TYPE i.
    SELECT SINGLE area FROM enlfdir INTO area WHERE funcname = func.
    CHECK sy-subrc = 0 AND can_display( kind = 'FUGR' name = area ) = abap_true.
    CALL FUNCTION 'FUNCTION_EXISTS' EXPORTING funcname = func IMPORTING include = inc EXCEPTIONS OTHERS = 1.
    CHECK sy-subrc = 0 AND inc IS NOT INITIAL AND may_scan_program( inc ) = abap_true.
    APPEND target( kind = 'FUNC' name = func role = 'EXIT_FUNCTION' ) TO result-source_targets.
    " 仅为定位语句读活动函数 Include；源码正文由 READ_SOURCE 分页返回。
    READ REPORT inc INTO source STATE 'A'.
    IF sy-subrc <> 0.
      APPEND 'Function include unavailable.' TO result-notes.
      RETURN.
    ENDIF.
    SCAN ABAP-SOURCE source TOKENS INTO tokens STATEMENTS INTO statements WITHOUT TRMAC.
    IF sy-subrc > 1.
      APPEND 'Function include could not be scanned.' TO result-notes.
      RETURN.
    ENDIF.
    CREATE OBJECT repo.
    LOOP AT statements INTO DATA(stmt).
      READ TABLE tokens INDEX stmt-from INTO first.
      CHECK sy-subrc = 0.
      IF first-str = 'ENDFUNCTION'.
        CLEAR within_func.
      ENDIF.
      CHECK stmt-to > stmt-from.
      next_token = stmt-from + 1.
      READ TABLE tokens INDEX next_token INTO second.
      CHECK sy-subrc = 0.
      IF first-str = 'FUNCTION'.
        within_func = boolc( second-str = func ).
        CONTINUE.
      ENDIF.
      CHECK within_func = abap_true AND first-str = 'INCLUDE' AND second-str <> 'TYPE' AND second-str <> 'STRUCTURE'.
      SELECT SINGLE subc FROM trdir INTO subc WHERE name = second-str AND subc = 'I'.
      IF sy-subrc <> 0.
        APPEND 'Direct INCLUDE has no available source target.' TO result-notes.
        CONTINUE.
      ENDIF.
      CHECK can_display( kind = 'PROG' name = second-str ) = abap_true.
      DATA(probe) = repo->read_object( iv_object_type = 'INCL' iv_object_name = second-str
                                      iv_start_line = 1 iv_end_line = 1 iv_max_lines = 1 ).
      CHECK probe-success = abap_true.
      APPEND target( kind = 'INCL' name = second-str role = 'DIRECT_INCLUDE' origin = inc
                     row = first-row verified = 'YES' ) TO result-source_targets.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
