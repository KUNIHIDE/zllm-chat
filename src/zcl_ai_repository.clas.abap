CLASS zcl_ai_repository DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    CONSTANTS:
      gc_default_max_lines TYPE i VALUE 1200,
      gc_hard_max_lines    TYPE i VALUE 2000,
      gc_default_max_result TYPE i VALUE 20,
      gc_hard_max_result    TYPE i VALUE 100.

    TYPES:
      BEGIN OF ty_read_result,
        success        TYPE sap_bool,
        object_type    TYPE string,
        object_name    TYPE string,
        include_name   TYPE string,
        start_line     TYPE i,
        end_line       TYPE i,
        total_lines    TYPE i,
        returned_lines TYPE i,
        truncated      TYPE sap_bool,
        source         TYPE string,
        message        TYPE string,
        range_complete  TYPE sap_bool,
        next_start_line TYPE i,

        " 物理 Include 的整份活动源码指纹。函数相对行号另保留，不与物理行号混用。
        physical_include TYPE string,
        physical_start_line TYPE i,
        physical_end_line TYPE i,
        source_sha256 TYPE string,
      END OF ty_read_result.

    TYPES: BEGIN OF ty_source_target,
             object_type TYPE string,
             object_name TYPE string,
             start_line TYPE i,
             end_line TYPE i,
             max_lines TYPE i,
           END OF ty_source_target.

    TYPES:
      BEGIN OF ty_search_match,
        object_type   TYPE string,
        object_name   TYPE string,
        include_name  TYPE string,
        line_number   TYPE i,
        source_line   TYPE string,
        context       TYPE string,
         read_source_args TYPE ty_source_target,
      END OF ty_search_match.

    TYPES:
      ty_search_matches TYPE STANDARD TABLE OF ty_search_match
                         WITH DEFAULT KEY.

    TYPES:
      BEGIN OF ty_search_result,
        success          TYPE sap_bool,
        query            TYPE string,
        search_mode      TYPE string,
        object_type      TYPE string,
        scope            TYPE string,
        scanned_objects  TYPE i,
        match_count      TYPE i,
        truncated        TYPE sap_bool,
        matches          TYPE ty_search_matches,
        message          TYPE string,
        package_name     TYPE string,
        read_objects     TYPE i,
        failed_objects   TYPE i,
        unavailable_objects TYPE i,
        stop_reason      TYPE string,
        main_program     TYPE string,
        physical_include TYPE string,
      END OF ty_search_result.

    TYPES: BEGIN OF ty_ddic_field,
             field_name   TYPE string,
             field_text   TYPE string,
             data_element TYPE string,
             type_name    TYPE string,
             data_type    TYPE string,
             length       TYPE i,
             decimals     TYPE i,
             domain_name     TYPE string,
             is_key          TYPE abap_bool,
             reference_table TYPE string,
             reference_field TYPE string,
           END OF ty_ddic_field.
    TYPES ty_ddic_fields TYPE STANDARD TABLE OF ty_ddic_field WITH EMPTY KEY.
    TYPES: BEGIN OF ty_data_element_detail,
             description TYPE string,
             label_short TYPE string,
             label_medium TYPE string,
             label_long TYPE string,
             heading TYPE string,
             domain_name TYPE string,
             data_type TYPE string,
             length TYPE i,
             decimals TYPE i,
             reference_kind TYPE string,
             reference_name TYPE string,
           END OF ty_data_element_detail.
    TYPES: BEGIN OF ty_fixed_value,
             kind TYPE string,
             low TYPE string,
             high TYPE string,
             text TYPE string,
           END OF ty_fixed_value.
    TYPES ty_fixed_values TYPE STANDARD TABLE OF ty_fixed_value WITH EMPTY KEY.
    TYPES: BEGIN OF ty_domain_detail,
             description TYPE string,
             data_type TYPE string,
             length TYPE i,
             decimals TYPE i,
             conversion_exit TYPE string,
             value_table TYPE string,
             fixed_values_requested TYPE abap_bool,
             fixed_values TYPE ty_fixed_values,
           END OF ty_domain_detail.
    TYPES: BEGIN OF ty_ddic_result,
             success     TYPE sap_bool,
             message     TYPE string,
             object_name TYPE string,
             object_kind TYPE string,
             fields      TYPE ty_ddic_fields,
             data_element_detail TYPE ty_data_element_detail,
             domain_detail TYPE ty_domain_detail,
           END OF ty_ddic_result.
    TYPES: BEGIN OF ty_info_input,
             object_type TYPE string,
             object_name TYPE string,
             package_name TYPE string,
           END OF ty_info_input,
           BEGIN OF ty_object_info,
             object_type TYPE string,
             object_name TYPE string,
             owner_type TYPE string,
             owner_name TYPE string,
             package_name TYPE string,
             physical_include TYPE string,
             source_target TYPE ty_source_target,
             source_status TYPE string,
             transaction_kind TYPE string,
             transaction_text TYPE string,
             transaction_language TYPE sylangu,
             entry_screen TYPE tstc-dypno,
             entry_package TYPE string,
             metadata_origin TYPE string,
             adt_type TYPE string,
           END OF ty_object_info,
           ty_object_infos TYPE STANDARD TABLE OF ty_object_info WITH EMPTY KEY,
           BEGIN OF ty_info_result,
             status TYPE string,
             message TYPE string,
             objects TYPE ty_object_infos,
             search_limited TYPE abap_bool,
           END OF ty_info_result.
    METHODS get_object_info IMPORTING input TYPE ty_info_input iv_include_transactions TYPE abap_bool DEFAULT abap_false
                                      iv_adt_lookup TYPE abap_bool DEFAULT abap_false
                            RETURNING VALUE(result) TYPE ty_info_result.
    METHODS search_adt_catalog IMPORTING input TYPE ty_info_input RETURNING VALUE(result) TYPE ty_info_result.
    METHODS list_package_objects IMPORTING input TYPE ty_info_input iv_limit TYPE i
                                 RETURNING VALUE(result) TYPE ty_info_result.
    METHODS read_ddic
      IMPORTING iv_object_name TYPE string
                iv_field_name  TYPE string OPTIONAL
                iv_object_type TYPE string DEFAULT 'TABL'
                iv_include_fixed_values TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(rs_result) TYPE ty_ddic_result.

    " 详情定位器与最终读取入口共用同一套物理源码核权规则。
    CLASS-METHODS may_read_program IMPORTING program TYPE progname RETURNING VALUE(allowed) TYPE abap_bool.
    METHODS read_object
      IMPORTING
        iv_object_type TYPE string
        iv_object_name TYPE string
        iv_start_line  TYPE i DEFAULT 1
        iv_end_line    TYPE i DEFAULT 0
        iv_max_lines   TYPE i DEFAULT 1200
      RETURNING
        VALUE(rs_result) TYPE ty_read_result.

    METHODS search_code
      IMPORTING
        iv_query          TYPE string
        iv_search_mode    TYPE string DEFAULT 'TEXT'
        iv_object_type    TYPE string DEFAULT 'ALL'
        iv_scope          TYPE string DEFAULT ''
        iv_package        TYPE string DEFAULT ''
        iv_main_program   TYPE string DEFAULT ''
        iv_physical_include TYPE string DEFAULT ''
        iv_max_results    TYPE i DEFAULT 20
        iv_context_before TYPE i DEFAULT 3
        iv_context_after  TYPE i DEFAULT 5
        iv_case_sensitive TYPE sap_bool DEFAULT space
        iv_global_search TYPE abap_bool DEFAULT abap_false
      RETURNING
        VALUE(rs_result) TYPE ty_search_result.

  PRIVATE SECTION.

    TYPES ty_program_name_range TYPE RANGE OF trdir-name.

    TYPES:
      ty_source TYPE seop_source_string.

    " 只在调用方给出的单个活动源码内识别完整语句。不展开 INCLUDE，不搜索同名例程。
    CLASS-METHODS form_window IMPORTING source TYPE ty_source routine TYPE string
      EXPORTING first TYPE i last TYPE i.

    TYPES:
      BEGIN OF ty_program,
        name TYPE trdir-name,
        subc TYPE trdir-subc,
      END OF ty_program.

    TYPES:
      ty_programs TYPE STANDARD TABLE OF ty_program
                   WITH DEFAULT KEY.

    METHODS scoped_search_programs
      IMPORTING iv_main TYPE progname iv_include TYPE progname
      RETURNING VALUE(rt_programs) TYPE ty_programs.

    METHODS read_ddic_fields
      IMPORTING iv_name TYPE tabname iv_field TYPE string
      CHANGING cs_result TYPE ty_ddic_result.
    METHODS read_ddic_data_element
      IMPORTING iv_name TYPE ddobjname
      CHANGING cs_result TYPE ty_ddic_result.
    METHODS read_ddic_domain
      IMPORTING iv_name TYPE ddobjname iv_fixed_values TYPE abap_bool
      CHANGING cs_result TYPE ty_ddic_result.

    METHODS add_fugr_includes
      IMPORTING
        iv_package    TYPE tadir-devclass
        it_name_range TYPE ty_program_name_range
      CHANGING
        ct_programs   TYPE ty_programs.

    METHODS add_package_method_includes
      IMPORTING
        iv_package    TYPE tadir-devclass
        it_name_range TYPE ty_program_name_range
      CHANGING
        ct_programs   TYPE ty_programs.



    CLASS-METHODS visible_program_owner IMPORTING program TYPE progname RETURNING VALUE(key) TYPE tadir.
    CLASS-METHODS directory_entry IMPORTING kind TYPE tadir-object name TYPE tadir-obj_name RETURNING VALUE(key) TYPE tadir.
    METHODS describe_object IMPORTING kind TYPE string name TYPE string package_name TYPE string
                            RETURNING VALUE(info) TYPE ty_object_info.
    METHODS describe_function_group IMPORTING name TYPE string package_name TYPE string
                                    RETURNING VALUE(info) TYPE ty_object_info.
    METHODS describe_transaction IMPORTING name TYPE string package_name TYPE string
                                 RETURNING VALUE(info) TYPE ty_object_info.
    METHODS search_adt_objects IMPORTING name TYPE string kind TYPE string package_name TYPE string
                                        metadata_only TYPE abap_bool DEFAULT abap_false
                               RETURNING VALUE(result) TYPE ty_info_result.
    METHODS describe_adt_hit IMPORTING name TYPE string lookup_kind TYPE string adt_type TYPE string package_name TYPE string
                             RETURNING VALUE(info) TYPE ty_object_info.
    CLASS-METHODS directory_allowed IMPORTING key TYPE tadir auth_group TYPE trdir-secu
                                    RETURNING VALUE(allowed) TYPE abap_bool.
    CLASS-METHODS display_allowed IMPORTING kind TYPE tadir-object name TYPE tadir-obj_name
                                            auth_group TYPE trdir-secu OPTIONAL
                                  RETURNING VALUE(allowed) TYPE abap_bool.
    CLASS-METHODS may_read_object IMPORTING kind TYPE string name TYPE string RETURNING VALUE(allowed) TYPE abap_bool.

    METHODS read_report_source
      IMPORTING
        iv_program TYPE string
      EXPORTING
        et_source  TYPE ty_source
      CHANGING
        cv_message TYPE string
      RETURNING
        VALUE(rv_success) TYPE sap_bool.

    METHODS read_method_source
      IMPORTING
        iv_object_name TYPE string
      EXPORTING
        et_source     TYPE ty_source
      CHANGING
        cv_include_name TYPE string
        cv_message      TYPE string
      RETURNING
        VALUE(rv_success) TYPE sap_bool.

    METHODS read_class_source
      IMPORTING
        iv_class_name TYPE string
      EXPORTING
        et_source TYPE ty_source
      CHANGING
        cv_message TYPE string
      RETURNING
        VALUE(rv_success) TYPE sap_bool.

    METHODS read_interface_source
      IMPORTING
        iv_interface_name TYPE string
      EXPORTING
        et_source TYPE ty_source
      CHANGING
        cv_message TYPE string
      RETURNING
        VALUE(rv_success) TYPE sap_bool.

    CLASS-METHODS physical_digest IMPORTING source TYPE ty_source RETURNING VALUE(value) TYPE string.
    METHODS read_function_source
      IMPORTING
        iv_function_name TYPE string
      EXPORTING
        ev_first TYPE i
        ev_digest TYPE string
        et_source TYPE ty_source
      CHANGING
        cv_include_name TYPE string
        cv_message TYPE string
      RETURNING
        VALUE(rv_success) TYPE sap_bool.

    METHODS slice_source
      IMPORTING
        it_source TYPE ty_source
        iv_start_line TYPE i
        iv_end_line TYPE i
        iv_max_lines TYPE i
      EXPORTING
        ev_start_line TYPE i
        ev_end_line TYPE i
        ev_returned_lines TYPE i
        ev_truncated TYPE sap_bool
        ev_next_start_line TYPE i
        ev_source TYPE string.

    METHODS source_context
      IMPORTING
        it_source TYPE ty_source
        iv_match_line TYPE i
        iv_before TYPE i
        iv_after TYPE i
      RETURNING
        VALUE(rv_context) TYPE string.

    METHODS search_native
      IMPORTING
        iv_query          TYPE string
        iv_search_mode    TYPE string
        iv_object_type    TYPE string
        iv_scope          TYPE string
        iv_package        TYPE string
        iv_main_program   TYPE string
        iv_physical_include TYPE string
        iv_max_results    TYPE i
        iv_context_before TYPE i
        iv_context_after  TYPE i
        iv_case_sensitive TYPE sap_bool
      RETURNING
        VALUE(rs_result) TYPE ty_search_result.

ENDCLASS.



CLASS ZCL_AI_REPOSITORY IMPLEMENTATION.


  METHOD add_fugr_includes.
  TYPES: BEGIN OF ty_pool,
           master TYPE d010inc-master,
           area   TYPE tadir-obj_name,
         END OF ty_pool,
         BEGIN OF ty_member,
           master TYPE d010inc-master,
           name   TYPE tadir-obj_name,
         END OF ty_member.

  DATA: lt_areas   TYPE STANDARD TABLE OF tadir-obj_name,
        lv_area    TYPE tadir-obj_name,
        lt_pools   TYPE HASHED TABLE OF ty_pool WITH UNIQUE KEY master,
        ls_pool    TYPE ty_pool,
        lt_members TYPE STANDARD TABLE OF ty_member,
        ls_member  TYPE ty_member,
        lt_foreign TYPE SORTED TABLE OF tadir-obj_name
                        WITH UNIQUE KEY table_line,
         lv_area_arg TYPE rs38l-area,
        lv_program  TYPE rs38l-include,
        lv_include  TYPE rs38l-include,
        lv_group    TYPE rs38l-area,
        lv_ns       TYPE rs38l-namespace,
        lv_not_incl TYPE c LENGTH 1,
        lv_owner    TYPE tadir-obj_name,
        ls_program  TYPE ty_program.

  " 名称范围作用于所属函数组，例如 ZBASE_TOOL，而非物理 Include 的 L 前缀。
  IF iv_package IS INITIAL.
    " 无包且无名称限制时，调用方已直接从 TRDIR 取得全部 Include。
    CHECK it_name_range IS NOT INITIAL.
    SELECT obj_name INTO TABLE lt_areas FROM tadir
      WHERE pgmid = 'R3TR' AND object = 'FUGR' AND obj_name IN it_name_range.
  ELSE.
    SELECT obj_name INTO TABLE lt_areas FROM tadir
      WHERE pgmid = 'R3TR' AND object = 'FUGR'
        AND devclass = iv_package AND obj_name IN it_name_range.
  ENDIF.

  LOOP AT lt_areas INTO lv_area.
    lv_area_arg = lv_area.
    CLEAR lv_program.
    CALL FUNCTION 'FUNCTION_INCLUDE_CONCATENATE'
      CHANGING
        complete_area = lv_area_arg
        program       = lv_program
      EXCEPTIONS
        OTHERS        = 1.
    IF sy-subrc = 0 AND lv_program IS NOT INITIAL.
      ls_pool-master = lv_program.
      ls_pool-area = lv_area.
      INSERT ls_pool INTO TABLE lt_pools.
    ENDIF.
  ENDLOOP.
  CHECK lt_pools IS NOT INITIAL.

  " D010INC relates a main program to its includes. Shared sources
  " are present here as well; ownership is checked below.
  SELECT r~master r~include INTO TABLE lt_members
    FROM d010inc AS r INNER JOIN trdir AS p ON p~name = r~include
    FOR ALL ENTRIES IN lt_pools
    WHERE r~master = lt_pools-master AND p~subc = 'I'.
  CHECK lt_members IS NOT INITIAL.

  " 仅在指定包时排除显式登记在其他包的独立 PROG。
  IF iv_package IS NOT INITIAL.
    SELECT obj_name INTO TABLE lt_foreign
      FROM tadir FOR ALL ENTRIES IN lt_members
      WHERE pgmid = 'R3TR' AND object = 'PROG'
        AND obj_name = lt_members-name AND devclass <> iv_package.
  ENDIF.

  LOOP AT lt_members INTO ls_member.
    READ TABLE lt_foreign WITH TABLE KEY table_line = ls_member-name
      TRANSPORTING NO FIELDS.
    IF sy-subrc = 0.
      CONTINUE.
    ENDIF.

    READ TABLE lt_pools INTO ls_pool
      WITH TABLE KEY master = ls_member-master.
    IF sy-subrc <> 0.
      CONTINUE.
    ENDIF.

    " Keep the physical name: the SAP splitter can strip a namespace
    " from its CHANGING parameter.
    lv_include = ls_member-name.
    CLEAR: lv_ns, lv_group, lv_not_incl.
    CALL FUNCTION 'FUNCTION_INCLUDE_SPLIT'
      IMPORTING
        namespace           = lv_ns
        group               = lv_group
        no_function_include = lv_not_incl
      CHANGING
        include             = lv_include
      EXCEPTIONS
        OTHERS              = 1.
    IF sy-subrc <> 0 OR lv_not_incl IS NOT INITIAL
                     OR lv_group IS INITIAL.
      CONTINUE.
    ENDIF.
    CONCATENATE lv_ns lv_group INTO lv_owner.
    IF lv_owner = ls_pool-area.
      ls_program-name = ls_member-name.
      ls_program-subc = 'I'.
      APPEND ls_program TO ct_programs.
    ENDIF.
  ENDLOOP.
ENDMETHOD.


  METHOD add_package_method_includes.
  TYPES: BEGIN OF ty_candidate,
           name TYPE tadir-obj_name,
         END OF ty_candidate.

  DATA: lt_classes    TYPE STANDARD TABLE OF tadir-obj_name,
        lv_obj_name   TYPE tadir-obj_name,
        lv_class      TYPE seoclsname,
        lt_methods    TYPE seop_methods_w_include,
        ls_method     TYPE seop_method_w_include,
        lt_candidates TYPE SORTED TABLE OF ty_candidate
                           WITH UNIQUE KEY name,
        ls_candidate  TYPE ty_candidate,
        lt_foreign    TYPE SORTED TABLE OF tadir-obj_name
                           WITH UNIQUE KEY table_line,
        ls_program    TYPE ty_program.

  CHECK iv_package IS NOT INITIAL.

  " 按全局类的登记包和类名范围选根对象。一个类对应多个方法 Include。
  SELECT obj_name INTO TABLE lt_classes
    FROM tadir
    WHERE pgmid = 'R3TR' AND object = 'CLAS'
      AND devclass = iv_package AND obj_name IN it_name_range.

  LOOP AT lt_classes INTO lv_obj_name.
    lv_class = lv_obj_name.
    CLEAR lt_methods.
    " 使用 SAP 提供的映射取得实际 Include；增强方法继续按默认值排除。
    CALL METHOD cl_oo_classname_service=>get_all_method_includes
      EXPORTING
        clsname            = lv_class
      RECEIVING
        result             = lt_methods
      EXCEPTIONS
        class_not_existing = 1
        OTHERS             = 2.
    IF sy-subrc <> 0.
      CONTINUE.
    ENDIF.

    LOOP AT lt_methods INTO ls_method.
      " 只收当前类拥有实现的物理源码。接口方法在实现类中也可有 Include。
      IF ls_method-cpdkey-clsname = lv_class
         AND ls_method-incname IS NOT INITIAL.
        ls_candidate-name = ls_method-incname.
        INSERT ls_candidate INTO TABLE lt_candidates.
      ENDIF.
    ENDLOOP.
  ENDLOOP.

  " 避免空驱动表导致 FOR ALL ENTRIES 放宽查询范围。
  CHECK lt_candidates IS NOT INITIAL.
  " 与函数组采用相同的包边界：若物理程序独立登记在别的包，直接排除。
  SELECT obj_name INTO TABLE lt_foreign
    FROM tadir FOR ALL ENTRIES IN lt_candidates
    WHERE pgmid = 'R3TR' AND object = 'PROG'
      AND obj_name = lt_candidates-name AND devclass <> iv_package.

  LOOP AT lt_candidates INTO ls_candidate.
    READ TABLE lt_foreign WITH TABLE KEY table_line = ls_candidate-name
      TRANSPORTING NO FIELDS.
    IF sy-subrc <> 0.
      " SEARCH_NATIVE 按该物理名称读取行表，READ_OBJECT(INCL) 使用同一坐标。
      ls_program-name = ls_candidate-name.
      ls_program-subc = 'I'.
      APPEND ls_program TO ct_programs.
    ENDIF.
  ENDLOOP.
ENDMETHOD.


  METHOD read_class_source.

    DATA:
      lv_clskey TYPE seoclskey,
      lo_instance TYPE REF TO object,
      lo_source   TYPE REF TO object,
      lo_old_source TYPE REF TO object.


    CLEAR:
      et_source,
      cv_message.


    lv_clskey = iv_class_name.


    "---------------------------------------------------------------
    " Preferred path:
    " CL_OO_FACTORY -> CREATE_CLIF_SOURCE
    "
    " Dynamic invocation is intentional for 7.40 compatibility.
    "---------------------------------------------------------------

    TRY.

        CALL METHOD ('CL_OO_FACTORY')=>('CREATE_INSTANCE')
          RECEIVING
            result = lo_instance.


        IF lo_instance IS BOUND.

          CALL METHOD lo_instance->('CREATE_CLIF_SOURCE')
            EXPORTING
              clif_name = lv_clskey
              version   = 'A'
            RECEIVING
              result = lo_source.


          IF lo_source IS BOUND.

            CALL METHOD lo_source->('GET_SOURCE')
              IMPORTING
                source = et_source.

          ENDIF.

        ENDIF.

      CATCH cx_sy_dyn_call_error.

        CLEAR et_source.

    ENDTRY.


    IF et_source IS NOT INITIAL.

      rv_success = abap_true.

      RETURN.

    ENDIF.


    "---------------------------------------------------------------
    " Compatibility fallback for older ABAP Objects implementation
    "---------------------------------------------------------------

    TRY.

        CREATE OBJECT lo_old_source
          TYPE ('CL_OO_SOURCE')
          EXPORTING
            clskey = lv_clskey.


        IF lo_old_source IS INITIAL.

          rv_success = abap_false.
          cv_message =
            'Unable to create CL_OO_SOURCE.'.

          RETURN.

        ENDIF.


        CALL METHOD lo_old_source->('READ')
          EXPORTING
            version = 'A'.


        CALL METHOD lo_old_source->('GET_OLD_SOURCE')
          RECEIVING
            old_source = et_source.


      CATCH cx_root INTO DATA(lx_class).

        rv_success = abap_false.
        cv_message = lx_class->get_text( ).

        RETURN.

    ENDTRY.


    IF et_source IS INITIAL.

      rv_success = abap_false.
      cv_message =
        'Class exists but no source was returned.'.

      RETURN.

    ENDIF.


    rv_success = abap_true.

  ENDMETHOD.


  METHOD physical_digest.
    " 与调用图及路径分析使用同一口径。只对经过读取检查的完整物理源码计算。
    CHECK source IS NOT INITIAL.
    TRY.
        cl_abap_message_digest=>calculate_hash_for_char(
          EXPORTING if_algorithm = 'SHA256' if_data = concat_lines_of( table = source sep = cl_abap_char_utilities=>newline )
          IMPORTING ef_hashstring = DATA(hex) ).
        value = to_lower( hex ).
      CATCH cx_root.
        CLEAR value.
    ENDTRY.
  ENDMETHOD.

  METHOD read_function_source.
    CLEAR: ev_first, ev_digest.
    DATA: lv_function TYPE rs38l-name, lv_include TYPE rs38l-include,
          lt_source TYPE ty_source, lt_tokens TYPE STANDARD TABLE OF stokes,
          lt_statements TYPE STANDARD TABLE OF sstmnt, ls_stmt TYPE sstmnt,
          ls_keyword TYPE stokes, ls_name TYPE stokes,
          lv_name_index TYPE i, lv_first TYPE i, lv_last TYPE i.
    CLEAR: et_source, cv_include_name, cv_message.
    IF strlen( iv_function_name ) > 30.
      cv_message = 'Function name exceeds 30 characters.'.
      RETURN.
    ENDIF.
    lv_function = iv_function_name.
    CALL FUNCTION 'FUNCTION_EXISTS'
      EXPORTING funcname = lv_function
      IMPORTING include = lv_include
      EXCEPTIONS function_not_exist = 1 OTHERS = 2.
    IF sy-subrc <> 0 OR lv_include IS INITIAL.
      cv_message = |Unable to locate the include for function { lv_function }.|.
      RETURN.
    ENDIF.
    IF may_read_program( lv_include ) = abap_false.
      cv_message = 'Source unavailable or display access denied.'. RETURN.
    ENDIF.
    cv_include_name = lv_include.
    READ REPORT lv_include INTO lt_source STATE 'A'.
    IF sy-subrc <> 0.
      cv_message = |Unable to read active function include: { lv_include }.|.
      RETURN.
    ENDIF.

    " 扫描语句只用于定位物理行，不展开 Include。注释和字符串内的关键字不构成语句。
    SCAN ABAP-SOURCE lt_source TOKENS INTO lt_tokens STATEMENTS INTO lt_statements WITHOUT TRMAC.
    IF sy-subrc > 1.
      cv_message = |Unable to scan active function include: { lv_include }.|.
      RETURN.
    ENDIF.
    LOOP AT lt_statements INTO ls_stmt.
      READ TABLE lt_tokens INDEX ls_stmt-from INTO ls_keyword.
      IF sy-subrc <> 0.
        CONTINUE.
      ENDIF.
      IF ls_keyword-str = 'FUNCTION'.
        IF lv_first > 0.
          EXIT.
        ENDIF.
        lv_name_index = ls_stmt-from + 1.
        CHECK lv_name_index <= ls_stmt-to.
        READ TABLE lt_tokens INDEX lv_name_index INTO ls_name.
        IF sy-subrc = 0 AND ls_name-str = lv_function.
          lv_first = ls_keyword-row.
        ENDIF.
      ELSEIF lv_first > 0 AND ls_keyword-str = 'ENDFUNCTION'
         AND ls_stmt-from = ls_stmt-to AND ls_stmt-terminator = '.'.
        lv_last = ls_stmt-trow.
        EXIT.
      ENDIF.
    ENDLOOP.
    IF lv_first = 0 OR lv_last < lv_first.
      cv_message = |Incomplete function boundaries for { lv_function } in { lv_include }.|.
      RETURN.
    ENDIF.
    " 沿用 FUNC 的函数内行号；INCL 读取仍以 Include 的物理行号为准。
    ev_first = lv_first.
    IF ev_digest IS REQUESTED. ev_digest = physical_digest( lt_source ). ENDIF.
    APPEND LINES OF lt_source FROM lv_first TO lv_last TO et_source.
    rv_success = abap_true.
  ENDMETHOD.

  METHOD read_interface_source.

    DATA:
      lv_clskey TYPE seoclskey.


    CLEAR:
      et_source,
      cv_message.


    lv_clskey = iv_interface_name.


    CALL FUNCTION 'SEO_INTERFACE_GET_SOURCE'
      EXPORTING
        cifkey = lv_clskey
        state  = 'A'
      IMPORTING
        source_expanded = et_source
      EXCEPTIONS
        OTHERS = 1.


    IF sy-subrc <> 0.

      rv_success = abap_false.
      data lc_subrc type char04 .
      lc_subrc = sy-subrc .

      CONCATENATE
        'SEO_INTERFACE_GET_SOURCE failed for'
        iv_interface_name
        'SY-SUBRC='
        lc_subrc
        INTO cv_message
        SEPARATED BY space.

      RETURN.

    ENDIF.


    rv_success = abap_true.

  ENDMETHOD.


METHOD read_method_source.


  DATA:
    lv_class_name       TYPE seoclsname,
    lv_method_name      TYPE seocpdname,
    ls_mtdkey           TYPE seocpdkey,
    lv_state            TYPE r3state,
    lv_incname          TYPE program,
    lv_with_enhancements TYPE seox_boolean.

  CLEAR:
    et_source,
    cv_include_name,
    cv_message.

  " Parse CLASS=>METHOD
  SPLIT iv_object_name
    AT '=>'
    INTO lv_class_name
         lv_method_name.

  IF lv_class_name IS INITIAL
     OR lv_method_name IS INITIAL.

    rv_success = abap_false.
    cv_message =
      'Method name must use CLASS=>METHOD format.'.
    RETURN.

  ENDIF.

  TRANSLATE lv_class_name TO UPPER CASE.
  TRANSLATE lv_method_name TO UPPER CASE.

  CLEAR ls_mtdkey.

  ls_mtdkey-clsname = lv_class_name.
  ls_mtdkey-cpdname = lv_method_name.

  lv_state = 'A'.

  " Use the exact SAP Dictionary type
  CLEAR lv_with_enhancements.

  CALL FUNCTION 'SEO_METHOD_GET_SOURCE'
    EXPORTING
      mtdkey           = ls_mtdkey
      state            = lv_state
      with_enhancements = lv_with_enhancements
    IMPORTING
      source_expanded  = et_source
      incname          = lv_incname
    EXCEPTIONS
      _internal_method_not_existing = 1
      _internal_class_not_existing  = 2
      version_not_existing          = 3
      inactive_new                  = 4
      inactive_deleted              = 5
      OTHERS                        = 6.

  IF sy-subrc <> 0.

    rv_success = abap_false.
      data lc_subrc type char04 .
      lc_subrc = sy-subrc .

    CONCATENATE
      'SEO_METHOD_GET_SOURCE failed for'
      iv_object_name
      'SY-SUBRC='
      lc_subrc
      INTO cv_message
      SEPARATED BY space.

    RETURN.

  ENDIF.

  " 在返回方法正文前核对实际物理 Include，含继承/重定义时由真实所有者决定。
  IF lv_incname IS INITIAL OR may_read_program( lv_incname ) = abap_false.
    CLEAR et_source.
    cv_message = 'Source unavailable or display access denied.'. RETURN.
  ENDIF.
  " PROGRAM -> STRING assignment is safe here
  cv_include_name = lv_incname.

  rv_success = abap_true.

ENDMETHOD.


  METHOD read_ddic.
    DATA: lv_name TYPE string, lv_field TYPE string, lv_type TYPE string,
          lv_tabname TYPE tabname, lv_objtype TYPE tadir-object,
          lv_package TYPE tadir-devclass.
    lv_type = iv_object_type.
    CONDENSE lv_type.
    TRANSLATE lv_type TO UPPER CASE.
    IF lv_type IS INITIAL.
      lv_type = 'TABL'.
    ENDIF.
    CASE lv_type.
      WHEN 'TABL' OR 'DTEL' OR 'DOMA'.
        lv_objtype = lv_type.
      WHEN OTHERS.
        rs_result-message = 'Unsupported object_type. Use TABL, DTEL or DOMA.'.
        RETURN.
    ENDCASE.
    lv_name = iv_object_name.
    lv_field = iv_field_name.
    CONDENSE: lv_name, lv_field.
    TRANSLATE: lv_name TO UPPER CASE, lv_field TO UPPER CASE.
    " 先验证字符串再赋给定长字段，避免过长名称被截成一个恰好存在的对象。
    IF lv_name IS INITIAL OR strlen( lv_name ) > 30 OR strlen( lv_field ) > 30
       OR lv_name CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/'
       OR lv_field CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/'.
      rs_result-message = 'Use an exact DDIC object and optional field name (up to 30 characters each).'.
      RETURN.
    ENDIF.
    IF lv_field IS NOT INITIAL AND lv_objtype <> 'TABL'.
      rs_result-message = 'field_name applies only to TABL.'.
      RETURN.
    ENDIF.
    IF iv_include_fixed_values IS NOT INITIAL AND lv_objtype <> 'DOMA'.
      rs_result-message = 'include_fixed_values applies only to DOMA.'.
      RETURN.
    ENDIF.
    lv_tabname = lv_name.
    rs_result-object_name = lv_name.

    " 精确读取可跨包；用目标对象实际所属包检查显示权限，不枚举包或读取业务表数据。
    SELECT SINGLE devclass INTO lv_package FROM tadir
      WHERE pgmid = 'R3TR' AND object = lv_objtype AND obj_name = lv_tabname AND delflag = space.
    IF sy-subrc <> 0.
      rs_result-message = 'DDIC object not found for the requested type.'.
      RETURN.
    ENDIF.
    AUTHORITY-CHECK OBJECT 'S_DEVELOP' ID 'ACTVT' FIELD '03'
      ID 'DEVCLASS' FIELD lv_package ID 'OBJTYPE' FIELD lv_objtype
      ID 'OBJNAME' FIELD lv_tabname ID 'P_GROUP' DUMMY.
    IF sy-subrc <> 0.
      rs_result-message = 'No display authorization for this DDIC definition.'.
      RETURN.
    ENDIF.
    CASE lv_objtype.
      WHEN 'TABL'.
        read_ddic_fields( EXPORTING iv_name = lv_tabname iv_field = lv_field
                          CHANGING cs_result = rs_result ).
      WHEN 'DTEL'.
        read_ddic_data_element( EXPORTING iv_name = lv_tabname CHANGING cs_result = rs_result ).
      WHEN 'DOMA'.
        read_ddic_domain( EXPORTING iv_name = lv_tabname iv_fixed_values = iv_include_fixed_values
                          CHANGING cs_result = rs_result ).
    ENDCASE.
  ENDMETHOD.

  METHOD read_ddic_fields.
    DATA: lv_tabclass TYPE dd02l-tabclass, lt_fields TYPE STANDARD TABLE OF dfies,
          lv_path TYPE dfies-lfieldname, lv_rc TYPE sy-subrc,
          ls_dfies TYPE dfies, ls_field TYPE ty_ddic_field.
    " 本工具只接受顶层字段名。给定路径时标准接口直接返回单行，空路径仍返回字段目录。
    lv_path = iv_field.
    CALL FUNCTION 'DDIF_FIELDINFO_GET'
      EXPORTING tabname = iv_name lfieldname = lv_path langu = sy-langu
                all_types = abap_true do_not_write = abap_true
      IMPORTING ddobjtype = lv_tabclass dfies_wa = ls_dfies
      TABLES dfies_tab = lt_fields
      EXCEPTIONS not_found = 1 internal_error = 2 OTHERS = 3.
    lv_rc = sy-subrc.
    IF lv_path IS NOT INITIAL.
      CLEAR lt_fields.
      IF lv_rc = 0.
        APPEND ls_dfies TO lt_fields.
      ELSEIF lv_rc = 1.
        " NOT_FOUND 同时表示对象或字段不存在。只读活动目录头恢复原来的分类和错误信息。
        CALL FUNCTION 'DDIF_NAMETAB_GET'
          EXPORTING tabname = iv_name all_types = abap_true
          IMPORTING ddobjtype = lv_tabclass
          EXCEPTIONS OTHERS = 1.
        lv_rc = sy-subrc.
      ENDIF.
    ENDIF.
    IF lv_rc <> 0.
      cs_result-message = 'Unable to read active DDIC field information.'.
      RETURN.
    ENDIF.
    CASE lv_tabclass.
      WHEN 'INTTAB'.
        cs_result-object_kind = 'STRUCTURE'.
      WHEN 'TRANSP' OR 'POOL' OR 'CLUSTER'.
        cs_result-object_kind = 'TABLE'.
      WHEN OTHERS.
        cs_result-message = 'Supported DDIC objects are tables and structures.'.
        RETURN.
    ENDCASE.

    LOOP AT lt_fields INTO ls_dfies.
      " 只列当前层，避免两个子结构内的同名字段被当成同一个字段。
      IF ls_dfies-lfieldname CS '-'.
        CONTINUE.
      ENDIF.
      IF iv_field IS NOT INITIAL AND iv_field <> ls_dfies-fieldname.
        CONTINUE.
      ENDIF.
      CLEAR ls_field.
      ls_field-field_name = ls_dfies-fieldname.
      ls_field-field_text = ls_dfies-fieldtext.
      IF ls_field-field_text IS INITIAL.
        ls_field-field_text = ls_dfies-scrtext_l.
      ENDIF.
      CASE ls_dfies-datatype.
        WHEN 'STRU' OR 'TTYP' OR 'REF'.
          ls_field-type_name = ls_dfies-rollname.
        WHEN OTHERS.
          ls_field-data_element = ls_dfies-rollname.
      ENDCASE.
      ls_field-domain_name = ls_dfies-domname.
      IF cs_result-object_kind = 'TABLE'.
        ls_field-is_key = ls_dfies-keyflag.
      ENDIF.
      ls_field-reference_table = ls_dfies-reftable.
      ls_field-reference_field = ls_dfies-reffield.
      ls_field-data_type = ls_dfies-datatype.
      " LENG 是字典定义长度；INTLEN 是内部存储字节数，两者不可互换。
      ls_field-length = ls_dfies-leng.
      ls_field-decimals = ls_dfies-decimals.
      APPEND ls_field TO cs_result-fields.
    ENDLOOP.
    IF iv_field IS NOT INITIAL AND cs_result-fields IS INITIAL.
      cs_result-message = 'Field not found in this DDIC definition.'.
      RETURN.
    ENDIF.
    cs_result-success = abap_true.
  ENDMETHOD.

  METHOD read_ddic_data_element.
    DATA: ls_element TYPE dd04v, lv_state TYPE ddgotstate.
    CALL FUNCTION 'DDIF_DTEL_GET'
      EXPORTING name = iv_name state = 'A' langu = sy-langu
      IMPORTING gotstate = lv_state dd04v_wa = ls_element
      EXCEPTIONS illegal_input = 1 OTHERS = 2.
    IF sy-subrc <> 0 OR lv_state <> 'A' OR ls_element-rollname IS INITIAL.
      cs_result-message = 'Unable to read the active data element.'.
      RETURN.
    ENDIF.
    cs_result-object_kind = 'DATA_ELEMENT'.
    cs_result-data_element_detail-description = ls_element-ddtext.
    cs_result-data_element_detail-label_short = ls_element-scrtext_s.
    cs_result-data_element_detail-label_medium = ls_element-scrtext_m.
    cs_result-data_element_detail-label_long = ls_element-scrtext_l.
    cs_result-data_element_detail-heading = ls_element-reptext.
    " 域引用才产生下一跳；直接给定类型的数据元素也可以独立读取。
    CASE ls_element-refkind.
      WHEN 'D'.
        cs_result-data_element_detail-domain_name = ls_element-domname.
      WHEN 'R'.
        " 引用定义也用 DOMNAME 存目标名；REFTYPE 决定它代表接口、类或其他类型。
        cs_result-data_element_detail-reference_name = ls_element-domname.
        CASE ls_element-reftype.
          WHEN 'C'. cs_result-data_element_detail-reference_kind = 'CLASS'.
          WHEN 'I'. cs_result-data_element_detail-reference_kind = 'INTERFACE'.
          WHEN 'E'. cs_result-data_element_detail-reference_kind = 'DATA_ELEMENT'.
          WHEN 'S'. cs_result-data_element_detail-reference_kind = 'STRUCTURE'.
          WHEN 'L'. cs_result-data_element_detail-reference_kind = 'TABLE_TYPE'.
          WHEN 'B'. cs_result-data_element_detail-reference_kind = 'BUILT_IN'.
          WHEN 'O'. cs_result-data_element_detail-reference_kind = 'OBJECT'.
          WHEN 'D'. cs_result-data_element_detail-reference_kind = 'DATA'.
          WHEN 'A'. cs_result-data_element_detail-reference_kind = 'ANY'.
          WHEN OTHERS. cs_result-data_element_detail-reference_kind = ls_element-reftype.
        ENDCASE.
    ENDCASE.
    cs_result-data_element_detail-data_type = ls_element-datatype.
    cs_result-data_element_detail-length = ls_element-leng.
    cs_result-data_element_detail-decimals = ls_element-decimals.
    cs_result-success = abap_true.
  ENDMETHOD.

  METHOD read_ddic_domain.
    DATA: ls_domain TYPE dd01v, lv_state TYPE ddgotstate,
          lt_values TYPE STANDARD TABLE OF dd07v,
          ls_value TYPE dd07v, ls_output TYPE ty_fixed_value.
    " 只查域头时不请求固定值内表，宽表的普通字段查询不会走到这里。
    IF iv_fixed_values = abap_true.
      CALL FUNCTION 'DDIF_DOMA_GET'
        EXPORTING name = iv_name state = 'A' langu = sy-langu
        IMPORTING gotstate = lv_state dd01v_wa = ls_domain
        TABLES dd07v_tab = lt_values
        EXCEPTIONS illegal_input = 1 OTHERS = 2.
    ELSE.
      CALL FUNCTION 'DDIF_DOMA_GET'
        EXPORTING name = iv_name state = 'A' langu = sy-langu
        IMPORTING gotstate = lv_state dd01v_wa = ls_domain
        EXCEPTIONS illegal_input = 1 OTHERS = 2.
    ENDIF.
    IF sy-subrc <> 0 OR lv_state <> 'A' OR ls_domain-domname IS INITIAL.
      cs_result-message = 'Unable to read the active domain.'.
      RETURN.
    ENDIF.
    cs_result-object_kind = 'DOMAIN'.
    cs_result-domain_detail-description = ls_domain-ddtext.
    cs_result-domain_detail-data_type = ls_domain-datatype.
    cs_result-domain_detail-length = ls_domain-leng.
    cs_result-domain_detail-decimals = ls_domain-decimals.
    cs_result-domain_detail-conversion_exit = ls_domain-convexit.
    " 域上的值表是建立外键时的建议；实际字段的检查表需查看该字段的外键关系。
    cs_result-domain_detail-value_table = ls_domain-entitytab.
    cs_result-domain_detail-fixed_values_requested = iv_fixed_values.
    SORT lt_values STABLE BY valpos.
    LOOP AT lt_values INTO ls_value.
      CLEAR ls_output.
      ls_output-kind = 'SINGLE'.
      IF ls_value-domvalue_h IS NOT INITIAL.
        ls_output-kind = 'INTERVAL'.
        ls_output-high = ls_value-domvalue_h.
      ENDIF.
      " 空白本身是合法固定值。用单个空格保留其 JSON 表示，数字保留前导零。
      IF ls_value-domvalue_l IS INITIAL.
        ls_output-low = ` `.
      ELSE.
        ls_output-low = ls_value-domvalue_l.
      ENDIF.
      ls_output-text = ls_value-ddtext.
      APPEND ls_output TO cs_result-domain_detail-fixed_values.
    ENDLOOP.
    cs_result-success = abap_true.
  ENDMETHOD.

  METHOD display_allowed.
    DATA(key) = directory_entry( kind = kind name = name ).
    allowed = directory_allowed( key = key auth_group = auth_group ).
  ENDMETHOD.

  METHOD directory_entry.
    IF kind = 'FUGR' OR kind = 'FUGS' OR kind = 'FUGX'.
      SELECT SINGLE pgmid object obj_name devclass delflag INTO CORRESPONDING FIELDS OF key
        FROM tadir WHERE pgmid = 'R3TR' AND obj_name = name
        AND ( object = 'FUGR' OR object = 'FUGS' OR object = 'FUGX' ).
    ELSE.
      SELECT SINGLE pgmid object obj_name devclass delflag INTO CORRESPONDING FIELDS OF key
        FROM tadir WHERE pgmid = 'R3TR' AND obj_name = name AND object = kind.
    ENDIF.
  ENDMETHOD.

  METHOD directory_allowed.
    CHECK key-devclass IS NOT INITIAL.
    IF key-object = 'CLAS' OR key-object = 'PROG'.
      CHECK key-obj_name <> 'ZCL_LLM_CLIENT_DEEPSEEK' AND key-obj_name NP 'ZCL_LLM_CLIENT_DEEPSEEK=*'
        AND zcl_ai_tool_search_sap_docs=>is_private_source( CONV string( key-obj_name ) ) = abap_false.
    ENDIF.
    DATA(auth_kind) = key-object.
    IF auth_kind = 'FUGS' OR auth_kind = 'FUGX'. auth_kind = 'FUGR'. ENDIF.
    AUTHORITY-CHECK OBJECT 'S_DEVELOP' ID 'ACTVT' FIELD '03' ID 'DEVCLASS' FIELD key-devclass
      ID 'OBJTYPE' FIELD auth_kind ID 'OBJNAME' FIELD key-obj_name ID 'P_GROUP' FIELD auth_group.
    allowed = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD may_read_program.
    DATA(key) = visible_program_owner( program ).
    allowed = boolc( key-object IS NOT INITIAL ).
  ENDMETHOD.

  METHOD visible_program_owner.
    DATA: resolved TYPE tadir, secu TYPE trdir-secu, owner TYPE tadir-obj_name,
          enhanced TYPE STANDARD TABLE OF enhname WITH EMPTY KEY, independent TYPE tadir-obj_name.
    CHECK zcl_ai_tool_search_sap_docs=>is_private_source( CONV string( program ) ) = abap_false.
    SELECT SINGLE secu FROM trdir INTO secu WHERE name = program.
    CHECK sy-subrc = 0.
    " 精确验证活动 ENHO 的反向登记。宿主程序的权限不能代替实现的权限。
    SELECT DISTINCT enhname FROM enhincinx INTO TABLE enhanced UP TO 2 ROWS
      WHERE enhinclude = program AND version = 'A' AND enhname <> space.
    IF lines( enhanced ) > 1. RETURN. ENDIF.
    independent = program.
    key = directory_entry( kind = 'PROG' name = independent ).
    IF key-object IS NOT INITIAL AND directory_allowed( key = key auth_group = secu ) IS INITIAL.
      CLEAR key. RETURN.
    ENDIF.
    IF enhanced IS NOT INITIAL.
      owner = enhanced[ 1 ].
      key = directory_entry( kind = 'ENHO' name = owner ).
      IF directory_allowed( key = key auth_group = secu ) IS INITIAL. CLEAR key. ENDIF.
      RETURN.
    ENDIF.
    IF key-object IS NOT INITIAL. RETURN. ENDIF.
    " 没有独立 PROG 条目的函数池、类池及其 Include，使用 CTS 的源码到仓库对象转换。
    CALL FUNCTION 'TR_TRANSFORM_TRDIR_TO_TADIR' EXPORTING iv_trdir_name = program IMPORTING es_tadir_keys = resolved
      EXCEPTIONS invalid_name_syntax = 1 error_message = 2 OTHERS = 3.
    CHECK sy-subrc = 0 AND resolved-pgmid = 'R3TR'.
    CASE resolved-object.
      WHEN 'CLAS' OR 'INTF' OR 'FUGR' OR 'FUGS' OR 'FUGX'.
        key = directory_entry( kind = resolved-object name = resolved-obj_name ).
        IF directory_allowed( key = key auth_group = secu ) IS INITIAL. CLEAR key. ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD get_object_info.
    DATA: name TYPE string, kind TYPE string, package_name TYPE string, kinds TYPE string_table,
          parts TYPE string_table, part TYPE string, info TYPE ty_object_info.
    name = to_upper( condense( input-object_name ) ).
    kind = to_upper( condense( input-object_type ) ).
    IF kind = 'TCODE'. kind = 'TRAN'. ENDIF.
    DATA(auto_type) = CONV abap_bool( boolc( kind IS INITIAL ) ).
    package_name = to_upper( condense( input-package_name ) ).
    IF iv_adt_lookup = abap_true AND ( name CS '*' OR kind = 'DEVC' OR kind = 'TABL' OR kind = 'DTEL' OR kind = 'DOMA' ).
      result = search_adt_objects( name = name kind = kind package_name = package_name ).
      RETURN.
    ENDIF.
    result-status = 'INVALID_INPUT'.
    IF name IS INITIAL OR name CA '*+?% ' OR strlen( package_name ) > 30 OR package_name CA '*+?% '.
      result-message = 'Use an exact repository name and an exact package or an empty package.'. RETURN.
    ENDIF.
    IF kind = 'METH' OR name CS '=>'.
      SPLIT name AT '=>' INTO TABLE parts.
      IF ( kind IS NOT INITIAL AND kind <> 'METH' ) OR lines( parts ) <> 2.
        result-message = 'Use CLASS=>METHOD or CLASS=>INTERFACE~METHOD.'. RETURN.
      ENDIF.
      " SEOCPDNAME 可容纳两个 30 字符名称及中间的 ~，逐段验证。
      DATA(owner_name) = parts[ 1 ]. DATA(component) = parts[ 2 ].
      IF owner_name IS INITIAL OR strlen( owner_name ) > 30 OR owner_name CA '=>~'
         OR component IS INITIAL OR component CA '=>' OR component CP '~*' OR component CP '*~'.
        result-message = 'Invalid qualified method name.'. RETURN.
      ENDIF.
      SPLIT component AT '~' INTO TABLE parts.
      IF lines( parts ) > 2. result-message = 'Invalid interface qualification.'. RETURN. ENDIF.
      LOOP AT parts INTO part.
        IF part IS INITIAL OR strlen( part ) > 30.
          result-message = 'Invalid method or interface name.'. RETURN.
        ENDIF.
      ENDLOOP.
      APPEND 'METH' TO kinds.
    ELSEIF strlen( name ) > 40 OR name CA '>~'.
      result-message = 'Invalid repository name.'. RETURN.
    ELSE.
      CASE kind.
        WHEN ''.
          " 程序和 Include 共用程序目录，只探测一次，再按活动程序类别归一。
          APPEND 'PROGRAM' TO kinds. APPEND 'CLAS' TO kinds. APPEND 'INTF' TO kinds. APPEND 'FUNC' TO kinds.
          IF iv_include_transactions = abap_true. APPEND 'TRAN' TO kinds. ENDIF.
        WHEN 'TRAN'.
          IF strlen( name ) > 20.
            result-message = 'Transaction codes have at most 20 characters.'. RETURN.
          ENDIF.
          APPEND kind TO kinds.
        WHEN 'FUGR'.
          DATA(area) = CONV rs38l-area( name ).
          IF area <> name OR name CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'.
            result-message = 'Use an exact function group name.'. RETURN.
          ENDIF.
          APPEND kind TO kinds.
        WHEN 'PROG' OR 'INCL' OR 'CLAS' OR 'INTF' OR 'FUNC'. APPEND kind TO kinds.
        WHEN OTHERS.
          result-message = 'Supported types: PROG, INCL, CLAS, INTF, FUGR, FUNC, METH, TRAN (TCODE).'. RETURN.
      ENDCASE.
    ENDIF.
    LOOP AT kinds INTO kind.
      IF kind = 'TRAN'.
        info = describe_transaction( name = name package_name = package_name ).
      ELSEIF kind = 'FUGR'.
        info = describe_function_group( name = name package_name = package_name ).
      ELSE.
        info = describe_object( kind = kind name = name package_name = package_name ).
      ENDIF.
      IF info IS NOT INITIAL. APPEND info TO result-objects. ENDIF.
    ENDLOOP.
    CASE lines( result-objects ).
      WHEN 0. result-status = 'NOT_FOUND'. result-message = 'No visible active object in the requested scope.'.
      WHEN 1. result-status = 'OK'.
      WHEN OTHERS. result-status = 'AMBIGUOUS'. result-message = 'Choose an object_type from objects and retry.'.
    ENDCASE.
    IF iv_adt_lookup = abap_true AND auto_type = abap_true AND result-status = 'NOT_FOUND' AND name NS '=>'.
      result = search_adt_objects( name = name kind = `` package_name = package_name metadata_only = abap_true ).
    ENDIF.
  ENDMETHOD.

  METHOD search_adt_objects.
    result-status = 'INVALID_INPUT'.
    IF kind IS NOT INITIAL AND kind <> 'PROG' AND kind <> 'INCL' AND kind <> 'CLAS' AND kind <> 'INTF'
      AND kind <> 'DEVC' AND kind <> 'TABL' AND kind <> 'DTEL' AND kind <> 'DOMA'.
      result-message = 'ADT name search supports PROG, INCL, CLAS, INTF, DEVC, TABL, DTEL and DOMA.'.
      RETURN.
    ENDIF.
    DATA(prefix) = name.
    DATA(is_prefix) = CONV abap_bool( boolc( name CS '*' ) ).
    IF is_prefix = abap_true AND strlen( name ) > 1.
      DATA(last) = strlen( name ) - 1.
      IF name+last(1) = '*'. prefix = name(last). ENDIF.
    ENDIF.
    IF prefix IS INITIAL OR strlen( prefix ) > 40 OR prefix CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
      OR ( is_prefix = abap_true AND strlen( prefix ) < 3 )
      OR strlen( package_name ) > 30 OR package_name CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'.
      result-message = 'Use an exact object name or at least three leading characters followed by one *, and an exact package or an empty package.'.
      RETURN.
    ENDIF.

    TRY.
        DATA(found) = zcl_ai_adt_reader=>search_objects( query = name kind = kind ).
        result-status = found-status.
        CASE found-status.
          WHEN 'OK'.
          WHEN 'NO_AUTHORITY'. result-message = 'ADT repository search access denied.'. RETURN.
          WHEN 'ADT_INVALID_RESPONSE'. result-message = 'ADT did not return a valid object reference list.'. RETURN.
          WHEN OTHERS. result-message = 'ADT repository search is unavailable.'. RETURN.
        ENDCASE.
        result-search_limited = found-limited.
        DATA(pattern) = prefix && '*'.
        LOOP AT found-items INTO DATA(hit).
          " SP03 会在部分程序的显示名后追加括号说明；对象目录只使用真实名称。
          DATA(canonical) = hit-name.
          FIND FIRST OCCURRENCE OF ` (` IN hit-name MATCH OFFSET DATA(suffix).
          IF sy-subrc = 0. canonical = hit-name(suffix). ENDIF.
          IF canonical IS INITIAL OR strlen( canonical ) > 40 OR canonical CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'. CONTINUE. ENDIF.
          IF ( is_prefix = abap_false AND canonical <> prefix ) OR ( is_prefix = abap_true AND canonical NP pattern ). CONTINUE. ENDIF.
          IF metadata_only = abap_true AND ( hit-adt_type CP 'PROG/*' OR hit-adt_type CP 'CLAS/*' OR hit-adt_type CP 'INTF/*' ). CONTINUE. ENDIF.
          DATA(info) = describe_adt_hit( name = canonical lookup_kind = kind adt_type = hit-adt_type package_name = package_name ).
          IF info IS NOT INITIAL AND NOT line_exists( result-objects[ object_type = info-object_type object_name = info-object_name ] ).
            APPEND info TO result-objects.
          ENDIF.
        ENDLOOP.
      CATCH cx_root.
        CLEAR result-objects.
        result-status = 'ADT_UNAVAILABLE'. result-message = 'Unable to complete ADT repository search.'. RETURN.
    ENDTRY.

    SORT result-objects BY object_name object_type.
    CLEAR result-message.
    IF result-search_limited = abap_true.
      result-message = 'The ADT candidate limit was reached before all results could be checked. Narrow the name or object type.'.
    ENDIF.
    IF result-objects IS INITIAL.
      IF result-search_limited = abap_true.
        result-status = 'SEARCH_INCOMPLETE'.
      ELSE.
        result-status = 'NOT_FOUND'. result-message = 'No visible object in the requested ADT search scope.'.
      ENDIF.
    ELSEIF is_prefix = abap_false AND lines( result-objects ) > 1.
      result-status = 'AMBIGUOUS'.
      IF result-message IS INITIAL. result-message = 'Choose an object_type from objects and retry.'. ENDIF.
    ELSE.
      result-status = 'OK'.
    ENDIF.
  ENDMETHOD.

  METHOD search_adt_catalog.
    result = search_adt_objects( name = to_upper( condense( input-object_name ) )
      kind = to_upper( condense( input-object_type ) ) package_name = to_upper( condense( input-package_name ) ) ).
  ENDMETHOD.

  METHOD list_package_objects.
    DATA(package) = to_upper( condense( input-object_name ) ).
    DATA(kind) = to_upper( condense( input-object_type ) ).
    result-status = 'INVALID_INPUT'.
    IF package IS INITIAL OR strlen( package ) > 30 OR package CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
       OR strlen( kind ) > 4 OR kind CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_' OR iv_limit < 1 OR iv_limit > 40.
      result-message = 'Use an exact package name, an optional repository object type, and a result limit from 1 to 40.'. RETURN.
    ENDIF.
    IF input-package_name IS NOT INITIAL AND input-package_name <> package.
      result-message = 'The package filter must agree with the package being listed.'. RETURN.
    ENDIF.
    DATA(anchor) = get_object_info( input = VALUE #( object_type = 'DEVC' object_name = package ) iv_adt_lookup = abap_true ).
    IF anchor-status <> 'OK'. result = anchor. RETURN. ENDIF.

    DATA keys TYPE STANDARD TABLE OF tadir WITH EMPTY KEY.
    DATA types TYPE RANGE OF tadir-object.
    IF kind IS NOT INITIAL. APPEND VALUE #( sign = 'I' option = 'EQ' low = kind ) TO types. ENDIF.
    CONSTANTS lc_scan_limit TYPE i VALUE 120.
    DATA(fetch) = lc_scan_limit + 1.
    SELECT object obj_name devclass delflag FROM tadir INTO CORRESPONDING FIELDS OF TABLE keys UP TO fetch ROWS
      WHERE pgmid = 'R3TR' AND devclass = package AND delflag = space AND object IN types ORDER BY object obj_name.
    result-search_limited = boolc( lines( keys ) > lc_scan_limit ).
    LOOP AT keys INTO DATA(key) TO lc_scan_limit.
      DATA(entry) = VALUE ty_object_info( ).
      IF key-object = 'PROG'.
        entry = describe_object( kind = 'PROGRAM' name = CONV #( key-obj_name ) package_name = package ).
        CHECK entry IS NOT INITIAL.
      ELSE.
        CHECK directory_allowed( key = key auth_group = space ) = abap_true.
        entry = VALUE #( object_type = key-object object_name = key-obj_name package_name = key-devclass
          owner_type = key-object owner_name = key-obj_name source_status = 'DIRECTORY_ENTRY' ).
      ENDIF.
      IF lines( result-objects ) >= iv_limit.
        result-search_limited = abap_true.
        result-message = 'The requested result limit was reached; the package contains additional visible entries in this scope.'.
        EXIT.
      ENDIF.
      entry-metadata_origin = 'TADIR_PACKAGE_DIRECTORY'.
      APPEND entry TO result-objects.
    ENDLOOP.
    IF result-search_limited = abap_true AND result-message IS INITIAL.
      result-message = 'The package directory scan reached its candidate limit; coverage of this scope is incomplete.'.
    ENDIF.
    IF result-objects IS INITIAL.
      result-status = COND #( WHEN result-search_limited = abap_true THEN 'SEARCH_INCOMPLETE' ELSE 'NOT_FOUND' ).
      IF result-message IS INITIAL. result-message = 'No visible directory entries in this package and type scope.'. ENDIF.
    ELSE.
      result-status = 'OK'.
    ENDIF.
  ENDMETHOD.

  METHOD describe_adt_hit.
    DATA(kind) = COND string( WHEN adt_type = 'PROG/P' THEN 'PROG' WHEN adt_type = 'PROG/I' THEN 'INCL'
      WHEN adt_type = 'CLAS/OC' THEN 'CLAS' WHEN adt_type = 'INTF/OI' THEN 'INTF' WHEN adt_type = 'DEVC/K' THEN 'DEVC'
      WHEN adt_type = 'TABL/DT' OR adt_type = 'TABL/DS' THEN 'TABL'
      WHEN adt_type = 'DTEL/DE' THEN 'DTEL' WHEN adt_type = 'DOMA/DD' THEN 'DOMA' ).
    CHECK kind IS NOT INITIAL AND ( lookup_kind IS INITIAL OR lookup_kind = kind ).
    IF kind = 'PROG' OR kind = 'INCL' OR kind = 'CLAS' OR kind = 'INTF'.
      info = describe_object( kind = kind name = name package_name = package_name ).
      CHECK info IS NOT INITIAL.
    ELSE.
      CHECK strlen( name ) <= 30.
      DATA(key) = directory_entry( kind = CONV #( kind ) name = CONV #( name ) ).
      CHECK key-delflag IS INITIAL AND ( package_name IS INITIAL OR package_name = key-devclass ).
      CHECK directory_allowed( key = key auth_group = space ) = abap_true.
      DATA dict_name TYPE ddobjname.
      dict_name = name.
      CASE kind.
        WHEN 'DEVC'. SELECT SINGLE devclass FROM tdevc INTO dict_name WHERE devclass = dict_name.
        WHEN 'TABL'. SELECT SINGLE tabname FROM dd02l INTO dict_name WHERE tabname = dict_name AND as4local = 'A'.
        WHEN 'DTEL'. SELECT SINGLE rollname FROM dd04l INTO dict_name WHERE rollname = dict_name AND as4local = 'A'.
        WHEN 'DOMA'. SELECT SINGLE domname FROM dd01l INTO dict_name WHERE domname = dict_name AND as4local = 'A'.
      ENDCASE.
      CHECK sy-subrc = 0.
      info = VALUE #( object_name = name object_type = kind package_name = key-devclass
        owner_type = key-object owner_name = key-obj_name source_status = 'METADATA_ONLY' ).
    ENDIF.
    info-metadata_origin = 'ADT_OBJECT_SEARCH'.
    info-adt_type = adt_type.
  ENDMETHOD.

  METHOD describe_transaction.
    DATA lv_tcode TYPE tstc-tcode.
    DATA entry TYPE tstc.
    DATA text TYPE tstct-ttext.
    DATA language TYPE tstct-sprsl.
    lv_tcode = name.
    CHECK lv_tcode = name.
    DATA(key) = directory_entry( kind = 'TRAN' name = CONV #( lv_tcode ) ).
    CHECK key-delflag IS INITIAL AND ( package_name IS INITIAL OR package_name = key-devclass ).
    CHECK directory_allowed( key = key auth_group = space ) = abap_true.
    SELECT SINGLE pgmna dypno cinfo INTO (entry-pgmna, entry-dypno, entry-cinfo) FROM tstc WHERE tcode = lv_tcode.
    CHECK sy-subrc = 0.

    info = VALUE #( object_type = 'TRAN' object_name = name owner_type = key-object owner_name = key-obj_name
                    package_name = key-devclass source_status = 'TRANSACTION_METADATA_ONLY' transaction_kind = 'OTHER' ).
    SELECT SINGLE ttext INTO text FROM tstct WHERE tcode = lv_tcode AND sprsl = sy-langu AND ttext <> space.
    IF sy-subrc = 0.
      language = sy-langu.
    ELSE.
      " 登录语言缺少文本时，优先英语，再使用一条可用文本并回显原语言。
      IF sy-langu <> 'E'.
        SELECT SINGLE ttext INTO text FROM tstct WHERE tcode = lv_tcode AND sprsl = 'E' AND ttext <> space.
        IF sy-subrc = 0. language = 'E'. ENDIF.
      ENDIF.
      IF language IS INITIAL.
        SELECT sprsl ttext INTO (language, text) FROM tstct UP TO 1 ROWS
          WHERE tcode = lv_tcode AND ttext <> space ORDER BY sprsl.
        ENDSELECT.
      ENDIF.
    ENDIF.
    info-transaction_text = text.
    info-transaction_language = language.

    " 只将直接对话或报表事务的活动程序作为可回读入口。其他事务保留已核实的身份。
    CASE entry-cinfo.
      WHEN '00' OR '04'. info-transaction_kind = 'DIALOG'.
      WHEN '80' OR '84'. info-transaction_kind = 'REPORT'.
      WHEN OTHERS. RETURN.
    ENDCASE.
    info-source_status = 'SOURCE_UNAVAILABLE'.
    CHECK entry-pgmna IS NOT INITIAL.
    DATA(program) = describe_object( kind = 'PROG' name = CONV #( entry-pgmna ) package_name = package_name ).
    CHECK program-source_status = 'READABLE'.
    info-source_status = program-source_status.
    info-source_target = program-source_target.
    info-entry_screen = entry-dypno.
    info-entry_package = program-package_name.
  ENDMETHOD.

  METHOD describe_function_group.
    DATA(key) = directory_entry( kind = 'FUGR' name = CONV #( name ) ).
    CHECK key-delflag IS INITIAL AND ( package_name IS INITIAL OR package_name = key-devclass ).
    CHECK directory_allowed( key = key auth_group = space ) = abap_true.

    info = VALUE #( object_type = 'FUGR' object_name = name owner_type = key-object owner_name = key-obj_name
                    package_name = key-devclass source_status = 'SOURCE_UNAVAILABLE' ).

    " 标准函数处理命名空间，随后用统一源码入口验证活动函数池及其实际归属。
    DATA area TYPE rs38l-area.
    DATA pool TYPE rs38l-include.
    DATA program_type TYPE trdir-subc.
    area = name.
    CALL FUNCTION 'FUNCTION_INCLUDE_CONCATENATE'
      CHANGING complete_area = area program = pool
      EXCEPTIONS OTHERS = 1.
    CHECK sy-subrc = 0 AND pool IS NOT INITIAL.
    SELECT SINGLE subc INTO program_type FROM trdir WHERE name = pool.
    CHECK sy-subrc = 0 AND program_type = 'F'.

    DATA(program) = describe_object( kind = 'PROG' name = CONV #( pool ) package_name = CONV #( key-devclass ) ).
    CHECK program-source_status = 'READABLE' AND program-owner_type = key-object
      AND program-owner_name = key-obj_name.
    info-source_status = program-source_status.
    info-source_target = program-source_target.
  ENDMETHOD.

  METHOD describe_object.
    DATA: key TYPE tadir, physical_key TYPE tadir, directory_name TYPE tadir-obj_name,
          program TYPE progname, subc TYPE trdir-subc, active TYPE reposrc-r3state,
          cls TYPE seoclsname, method TYPE seocpdkey, member TYPE seocpdname, func TYPE rs38l_fnam,
          area TYPE enlfdir-area, inc TYPE rs38l-include, version TYPE seoversion,
          actual_kind TYPE string, locatable TYPE abap_bool, source_status TYPE string.
    actual_kind = kind.
    directory_name = name.
    CASE kind.
      WHEN 'PROGRAM' OR 'PROG' OR 'INCL'.
        program = name.
        SELECT SINGLE subc INTO subc FROM trdir WHERE name = program.
        CHECK sy-subrc = 0.
        IF subc = 'I'. actual_kind = 'INCL'. ELSE. actual_kind = 'PROG'. ENDIF.
        CHECK kind = 'PROGRAM' OR kind = actual_kind.
        key = visible_program_owner( program ).
      WHEN 'CLAS' OR 'INTF'.
        CHECK strlen( name ) <= 30.
        cls = name.
        key = directory_entry( kind = CONV #( kind ) name = directory_name ).
        CHECK directory_allowed( key = key auth_group = space ) = abap_true.
        SELECT SINGLE version INTO version FROM seoclassdf WHERE clsname = cls AND version = '1'.
        CHECK sy-subrc = 0.
        locatable = abap_true.
      WHEN 'FUNC'.
        CHECK strlen( name ) <= 30.
        func = name.
        SELECT SINGLE area INTO area FROM enlfdir WHERE funcname = func.
        CHECK sy-subrc = 0 AND area IS NOT INITIAL.
        key = directory_entry( kind = 'FUGR' name = CONV #( area ) ).
        CHECK directory_allowed( key = key auth_group = space ) = abap_true.
        CHECK package_name IS INITIAL OR package_name = key-devclass.
        CALL FUNCTION 'FUNCTION_EXISTS' EXPORTING funcname = func IMPORTING include = inc
          EXCEPTIONS function_not_exist = 1 OTHERS = 2.
        CHECK sy-subrc = 0 AND inc IS NOT INITIAL.
        program = inc.
      WHEN 'METH'.
        SPLIT name AT '=>' INTO cls member.
        key = directory_entry( kind = 'CLAS' name = CONV #( cls ) ).
        IF key IS INITIAL.
          key = directory_entry( kind = 'INTF' name = CONV #( cls ) ).
        ENDIF.
        CHECK directory_allowed( key = key auth_group = space ) = abap_true.
        CHECK package_name IS INITIAL OR package_name = key-devclass.
        method-clsname = cls. method-cpdname = member.
        IF key-object = 'INTF'.
          " 接口方法只有活动声明；不要为它生成读取实现正文的参数。
          SELECT SINGLE version INTO version FROM vseomethod
            WHERE clsname = cls AND cmpname = member AND version = '1'.
          CHECK sy-subrc = 0.
          source_status = 'DECLARATION_ONLY'.
        ELSE.
          " 抽象方法只有声明。普通方法仍使用标准服务定位活动实现，包括重定义与接口实现。
          DATA abstract TYPE vseomethod-mtdabstrct.
          SELECT SINGLE mtdabstrct INTO abstract FROM vseomethod
            WHERE clsname = cls AND cmpname = member AND version = '1'.
          DATA(declared) = CONV abap_bool( boolc( sy-subrc = 0 ) ).
          IF abstract = abap_true.
            source_status = 'DECLARATION_ONLY'.
          ELSE.
            CALL FUNCTION 'SEO_METHOD_GET_SOURCE'
              EXPORTING mtdkey = method state = 'A' with_enhancements = abap_false
              IMPORTING incname = program EXCEPTIONS OTHERS = 1.
            IF sy-subrc <> 0 OR program IS INITIAL.
              CLEAR program.
              CHECK declared = abap_true.
              source_status = 'SOURCE_UNAVAILABLE'.
            ENDIF.
          ENDIF.
        ENDIF.
    ENDCASE.
    CHECK key-object IS NOT INITIAL AND key-delflag IS INITIAL.
    CHECK package_name IS INITIAL OR key-devclass = package_name.
    IF program IS NOT INITIAL.
      IF kind = 'METH' OR kind = 'FUNC'.
        physical_key = visible_program_owner( program ).
        CHECK physical_key-object IS NOT INITIAL AND physical_key-delflag IS INITIAL.
        CHECK package_name IS INITIAL OR physical_key-devclass = package_name.
      ENDIF.
      SELECT SINGLE r3state INTO active FROM reposrc WHERE progname = program AND r3state = 'A'.
      CHECK sy-subrc = 0.
      locatable = abap_true.
      IF actual_kind <> 'PROG'. info-physical_include = program. ENDIF.
    ENDIF.
    " 完成活动版本、权限和包归属核对后，再一次性发布结果。
    info-source_status = source_status.
    info-object_type = actual_kind. info-object_name = name.
    info-owner_type = key-object. info-owner_name = key-obj_name. info-package_name = key-devclass.
    IF locatable = abap_true.
      info-source_status = 'READABLE'.
      info-source_target-object_type = actual_kind. info-source_target-object_name = name.
      info-source_target-start_line = 1. info-source_target-max_lines = gc_default_max_lines.
    ENDIF.
  ENDMETHOD.

  METHOD may_read_object.
    DATA: program TYPE progname, obj TYPE tadir-obj_name, func TYPE rs38l_fnam, area TYPE enlfdir-area,
          cls TYPE seoclsname, meth TYPE seocpdname, pieces TYPE string_table.
    CASE kind.
      WHEN 'PROG' OR 'INCL'.
        program = name.
        CHECK program = name.
        allowed = may_read_program( program ).
      WHEN 'CLAS' OR 'INTF'.
        cls = name.
        CHECK cls = name.
        obj = cls.
        allowed = display_allowed( kind = CONV #( kind ) name = obj ).
      WHEN 'METH'.
        SPLIT name AT '=>' INTO TABLE pieces.
        CHECK lines( pieces ) = 2.
        cls = pieces[ 1 ]. meth = pieces[ 2 ].
        CHECK cls IS NOT INITIAL AND meth IS NOT INITIAL AND cls = pieces[ 1 ] AND meth = pieces[ 2 ].
        obj = cls.
        allowed = display_allowed( kind = 'CLAS' name = obj ).
      WHEN 'FUNC'.
        func = name.
        CHECK func = name.
        SELECT SINGLE area FROM enlfdir INTO area WHERE funcname = func.
        CHECK sy-subrc = 0 AND area IS NOT INITIAL.
        obj = area.
        allowed = display_allowed( kind = 'FUGR' name = obj ).
    ENDCASE.
  ENDMETHOD.

  METHOD form_window.
    CLEAR: first, last.
    DATA: tokens TYPE STANDARD TABLE OF stokes, statements TYPE STANDARD TABLE OF sstmnt,
          lo TYPE i, hi TYPE i, in_macro TYPE abap_bool, prior_end TYPE i.
    SCAN ABAP-SOURCE source TOKENS INTO tokens STATEMENTS INTO statements WITHOUT TRMAC.
    CHECK sy-subrc = 0.
    LOOP AT statements INTO DATA(stmt).
      CHECK stmt-from > 0 AND stmt-to >= stmt-from AND stmt-to <= lines( tokens ).
      DATA(head) = tokens[ stmt-from ].
      " 与相邻语句共用边界行时，不能按整行安全返回。
      IF hi > 0 AND head-row <= hi. RETURN. ENDIF.
      IF head-str = 'DEFINE'. in_macro = abap_true. ENDIF.
      IF in_macro = abap_true.
        IF head-str = 'END-OF-DEFINITION'. in_macro = abap_false. ENDIF.
        prior_end = stmt-trow.
        CONTINUE.
      ENDIF.
      IF head-str = 'FORM'.
        IF lo > 0 AND hi = 0. RETURN. ENDIF.
        IF stmt-to > stmt-from AND tokens[ stmt-from + 1 ]-str = routine.
          IF lo > 0 OR prior_end >= head-row OR stmt-terminator <> '.'. RETURN. ENDIF.
          lo = head-row.
        ENDIF.
      ELSEIF lo > 0 AND hi = 0 AND head-str = 'ENDFORM'.
        IF stmt-from <> stmt-to OR stmt-terminator <> '.'. RETURN. ENDIF.
        hi = stmt-trow.
      ENDIF.
      prior_end = stmt-trow.
    ENDLOOP.
    CHECK lo > 0 AND hi >= lo AND hi <= lines( source ).
    first = lo. last = hi.
  ENDMETHOD.

  METHOD read_object.
    DATA: first_row TYPE i, function_hash TYPE string.

    DATA:
      lv_object_type TYPE string,
      lv_object_name TYPE string,
      lv_message     TYPE string,
      lv_success     TYPE sap_bool,
      lv_include     TYPE string,
      lt_source      TYPE ty_source,
      lv_start       TYPE i,
      lv_end         TYPE i,
      lv_returned    TYPE i,
      lv_truncated   TYPE sap_bool,
      lv_source      TYPE string.

    CLEAR rs_result.

    lv_object_type = iv_object_type.
    lv_object_name = iv_object_name.

    TRANSLATE lv_object_type TO UPPER CASE.
    TRANSLATE lv_object_name TO UPPER CASE.

    CONDENSE lv_object_type.
    CONDENSE lv_object_name.

    rs_result-object_type = lv_object_type.
    rs_result-object_name = lv_object_name.

    IF zcl_ai_tool_search_sap_docs=>is_private_source( lv_object_name ) = abap_true.
      rs_result-message = 'Source is excluded from chat because it can contain connection credentials.'.
      RETURN.
    ENDIF.

    IF lv_object_type IS INITIAL.

      rs_result-message =
        'Object type is empty.'.

      RETURN.

    ENDIF.

    IF lv_object_name IS INITIAL.

      rs_result-message =
        'Object name is empty.'.

      RETURN.

    ENDIF.


    CASE lv_object_type.
      WHEN 'PROG' OR 'INCL' OR 'FUNC' OR 'METH' OR 'CLAS' OR 'INTF'.
        IF may_read_object( kind = lv_object_type name = lv_object_name ) = abap_false.
          rs_result-message = 'Source unavailable or display access denied.'. RETURN.
        ENDIF.
    ENDCASE.

    DATA(range_start) = iv_start_line.
    DATA(range_end) = iv_end_line.
    CASE lv_object_type.
      WHEN 'FORM'.
        " 用物理行分页；边界和回执来自同一次 READ REPORT，避免定位后源码变化。
        SPLIT lv_object_name AT '=>' INTO TABLE DATA(parts).
        rs_result-message = 'FORM requires one exact physical program or Include and one routine: PHYSICAL=>FORM_NAME.'.
        CHECK lines( parts ) = 2.
        lv_include = parts[ 1 ].
        DATA(routine) = parts[ 2 ].
        CHECK lv_include IS NOT INITIAL AND strlen( lv_include ) <= 40 AND lv_include CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$%'
          AND routine IS NOT INITIAL AND strlen( routine ) <= 30 AND routine CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$%-'.
        rs_result-message = 'Source unavailable or display access denied.'.
        CHECK may_read_program( CONV #( lv_include ) ) = abap_true.
        lv_success = read_report_source( EXPORTING iv_program = lv_include IMPORTING et_source = lt_source CHANGING cv_message = lv_message ).
        CHECK lv_success = abap_true.
        form_window( EXPORTING source = lt_source routine = routine IMPORTING first = DATA(lo) last = DATA(hi) ).
        rs_result-message = 'No unique, complete FORM within this physical source. No other source searched.'.
        CHECK lo > 0 AND hi >= lo.
        rs_result-message = 'Requested physical lines do not intersect this FORM.'.
        range_start = nmax( val1 = lo val2 = iv_start_line ).
        range_end = COND i( WHEN iv_end_line <= 0 THEN hi ELSE nmin( val1 = hi val2 = iv_end_line ) ).
        CHECK range_start <= range_end.
        rs_result-include_name = lv_include.

      WHEN 'PROG'
        OR 'INCL'.

        lv_success =
          me->read_report_source(
            EXPORTING
              iv_program = lv_object_name
            IMPORTING
              et_source  = lt_source
            CHANGING
              cv_message = lv_message ).


      WHEN 'METH'.

        lv_success =
          me->read_method_source(
            EXPORTING
              iv_object_name = lv_object_name
            IMPORTING
              et_source      = lt_source
            CHANGING
              cv_include_name = lv_include
              cv_message      = lv_message ).

        rs_result-include_name = lv_include.


      WHEN 'CLAS'.

        lv_success =
          me->read_class_source(
            EXPORTING
              iv_class_name = lv_object_name
            IMPORTING
              et_source = lt_source
            CHANGING
              cv_message = lv_message ).


      WHEN 'INTF'.

        lv_success =
          me->read_interface_source(
            EXPORTING
              iv_interface_name = lv_object_name
            IMPORTING
              et_source = lt_source
            CHANGING
              cv_message = lv_message ).


      WHEN 'FUNC'.

        lv_success =
          me->read_function_source(
            EXPORTING
              iv_function_name = lv_object_name
            IMPORTING
              ev_first       = first_row
              ev_digest      = function_hash
              et_source = lt_source
            CHANGING
              cv_include_name = lv_include
              cv_message = lv_message ).

        rs_result-include_name = lv_include.


      WHEN OTHERS.

        rs_result-message =
          'Unsupported object type. Supported: PROG, INCL, CLAS, INTF, METH, FUNC, FORM.'.

        RETURN.

    ENDCASE.


    IF lv_success <> abap_true.

      rs_result-message = lv_message.

      RETURN.

    ENDIF.


    DESCRIBE TABLE lt_source LINES rs_result-total_lines.


    IF rs_result-total_lines = 0.

      rs_result-success = abap_true.
      rs_result-range_complete = abap_true.
      rs_result-message =
        'Object exists but contains no source lines.'.

      RETURN.

    ENDIF.


    " 起点已过末行：请求成功，但没有可返回的行，实际起止行和续读起点均为 0。
    IF iv_start_line > rs_result-total_lines.
      rs_result-success = abap_true.
      rs_result-range_complete = abap_true.
      rs_result-message = 'Start line is past the end of the source.'.
      RETURN.
    ENDIF.

    me->slice_source(
      EXPORTING
        it_source = lt_source
        iv_start_line = range_start
        iv_end_line = range_end
        iv_max_lines = iv_max_lines
      IMPORTING
        ev_start_line = lv_start
        ev_end_line = lv_end
        ev_returned_lines = lv_returned
        ev_truncated = lv_truncated
        ev_next_start_line = rs_result-next_start_line
        ev_source = lv_source ).


    rs_result-success        = abap_true.
    rs_result-start_line     = lv_start.
    rs_result-end_line       = lv_end.
    rs_result-returned_lines = lv_returned.
    rs_result-truncated      = lv_truncated.
    " TRUNCATED 保留原来的对象末行语义；是否需要续页只看请求范围。
    IF rs_result-next_start_line = 0.
      rs_result-range_complete = abap_true.
    ENDIF.
    rs_result-source         = lv_source.
    rs_result-message        = 'Source read successfully.'.

    " 只有可验证的物理源码才发布位置。类/接口展开视图仍然使用原有对象内行号。
    CHECK lv_returned > 0 AND lv_start > 0 AND lv_end >= lv_start.
    DATA(physical) = lv_include.
    DATA(offset) = 0.
    CASE lv_object_type.
      WHEN 'INCL' OR 'PROG'.
        CHECK strlen( lv_object_name ) <= 40.
        physical = lv_object_name.
        rs_result-source_sha256 = physical_digest( lt_source ).
      WHEN 'FORM'.
        rs_result-message = |Active FORM physical lines { lo }-{ hi }. One physical source read, no repository search.|.
        rs_result-truncated = boolc( lv_end < hi ).
        rs_result-source_sha256 = physical_digest( lt_source ).
      WHEN 'FUNC'.
        CHECK first_row > 0.
        offset = first_row - 1.
        rs_result-source_sha256 = function_hash.
      WHEN 'METH'.
        " 方法展开正文不一定等于物理 Include，逐行相同才标为可对照。
        CHECK physical IS NOT INITIAL.
        DATA active_lines TYPE ty_source.
        DATA(program) = CONV progname( physical ).
        READ REPORT program INTO active_lines STATE 'A'.
        CHECK sy-subrc = 0 AND active_lines = lt_source.
        rs_result-source_sha256 = physical_digest( lt_source ).
      WHEN OTHERS. RETURN.
    ENDCASE.
    CHECK rs_result-source_sha256 IS NOT INITIAL AND physical IS NOT INITIAL.
    rs_result-physical_include = physical.
    rs_result-physical_start_line = lv_start + offset.
    rs_result-physical_end_line = lv_end + offset.

  ENDMETHOD.


  METHOD read_report_source.

    CLEAR:
      et_source,
      cv_message.

    data lc_program type program .
    lc_program = iv_program .

    READ REPORT lc_program INTO et_source STATE 'A'.

    IF sy-subrc <> 0.

      rv_success = abap_false.
      data lc_subrc type char04.
      lc_subrc = sy-subrc .

      CONCATENATE
        'READ REPORT failed:'
        iv_program
        'SY-SUBRC='
        lc_subrc
        INTO cv_message
        SEPARATED BY space.

      RETURN.

    ENDIF.

    rv_success = abap_true.

  ENDMETHOD.


  METHOD search_code.
    " ALL/CUSTOMER 是名称过滤条件，不能替代明确的全局搜索选择。
    IF condense( iv_main_program ) = space AND condense( iv_physical_include ) = space
        AND condense( iv_package ) = space AND iv_global_search <> abap_true.
      rs_result-stop_reason = 'ANCHOR_REQUIRED'.
      rs_result-message = 'Provide a physical Include, main program or package. Only for intentional repository-wide searches set global_search=true.'.
      RETURN.
    ENDIF.
    rs_result =
      me->search_native(
        iv_query          = iv_query
        iv_search_mode    = iv_search_mode
        iv_object_type    = iv_object_type
        iv_scope          = iv_scope
        iv_package        = iv_package
        iv_main_program   = iv_main_program
        iv_physical_include = iv_physical_include
        iv_max_results    = iv_max_results
        iv_context_before = iv_context_before
        iv_context_after  = iv_context_after
        iv_case_sensitive = iv_case_sensitive ).

  ENDMETHOD.


  METHOD scoped_search_programs.
    DATA unit TYPE ty_program.
    IF iv_main IS NOT INITIAL.
      SELECT SINGLE name subc INTO unit FROM trdir
        WHERE name = iv_main AND subc <> 'I'.
      IF sy-subrc <> 0 OR may_read_program( iv_main ) = abap_false. RETURN. ENDIF.
      IF iv_include IS INITIAL.
        SELECT DISTINCT p~name p~subc INTO TABLE rt_programs
          FROM d010inc AS d INNER JOIN trdir AS p ON p~name = d~include
          WHERE d~master = iv_main AND p~subc = 'I'.
        APPEND unit TO rt_programs.
        RETURN.
      ENDIF.
      SELECT SINGLE p~name p~subc INTO unit
        FROM d010inc AS d INNER JOIN trdir AS p ON p~name = d~include
        WHERE d~master = iv_main AND d~include = iv_include AND p~subc = 'I'.
    ELSE.
      SELECT SINGLE name subc INTO unit FROM trdir
        WHERE name = iv_include AND subc = 'I'.
    ENDIF.
    IF sy-subrc = 0 AND may_read_program( iv_include ) = abap_true.
      APPEND unit TO rt_programs.
    ENDIF.
  ENDMETHOD.

  METHOD search_native.

    DATA:
      lt_programs TYPE ty_programs,
      ls_program TYPE ty_program,
      lt_source TYPE ty_source,
      lv_line TYPE string,
      lv_compare_line TYPE string,
      lv_compare_query TYPE string,
      lo_regex TYPE REF TO cl_abap_regex,
      lx_regex_error TYPE REF TO cx_root,
      lv_error_text TYPE string,
      lv_ignore_case TYPE abap_bool,
      lv_line_number TYPE i,
      lv_scope TYPE string,
      lv_object_type TYPE string,
      lv_search_mode TYPE string,
      lv_max_results TYPE i,
      lv_context_before TYPE i,
      lv_context_after TYPE i,
      lt_subc_range TYPE RANGE OF trdir-subc,
      ls_subc LIKE LINE OF lt_subc_range,
      lt_name_range TYPE RANGE OF trdir-name,
      ls_name_range LIKE LINE OF lt_name_range,
      lv_package_text TYPE string,
      lv_package TYPE tadir-devclass,
      lv_scan_limit TYPE i VALUE 10000,

      ls_match TYPE ty_search_match.


    CLEAR rs_result.

    DATA(main_text) = to_upper( condense( iv_main_program ) ).
    DATA(include_text) = to_upper( condense( iv_physical_include ) ).
    DATA scoped TYPE abap_bool.
    scoped = boolc( main_text IS NOT INITIAL OR include_text IS NOT INITIAL ).
    rs_result-main_program = main_text.
    rs_result-physical_include = include_text.

    rs_result-success       = abap_true.
    rs_result-query         = iv_query.
    " 参数错误或正则执行中断时也返回明确的终止原因。
    rs_result-stop_reason   = 'ERROR'.


    lv_scope = iv_scope.
    lv_object_type = iv_object_type.
    lv_search_mode = iv_search_mode.


    TRANSLATE lv_scope TO UPPER CASE.
    TRANSLATE lv_object_type TO UPPER CASE.
    TRANSLATE lv_search_mode TO UPPER CASE.


    CONDENSE lv_scope.
    CONDENSE lv_object_type.
    CONDENSE lv_search_mode.
    " Tool 包装类会显式传入空值，此时方法参数的 DEFAULT 不生效。
    IF lv_search_mode IS INITIAL.
      lv_search_mode = 'TEXT'.
    ENDIF.
    IF lv_scope IS INITIAL.
      IF scoped = abap_true. lv_scope = 'ALL'. ELSE. lv_scope = 'CUSTOMER'. ENDIF.
    ENDIF.
    IF lv_object_type IS INITIAL.
      lv_object_type = 'ALL'.
    ENDIF.
    lv_package_text = iv_package.
    CONDENSE lv_package_text.
    TRANSLATE lv_package_text TO UPPER CASE.
    rs_result-search_mode = lv_search_mode.
    rs_result-scope = lv_scope.
    rs_result-object_type = lv_object_type.
    rs_result-package_name = lv_package_text.

    IF strlen( main_text ) > 40 OR strlen( include_text ) > 40
        OR main_text CA '*+?% ' OR include_text CA '*+?% '.
      rs_result-success = abap_false.
      rs_result-message = 'Use an exact main program or physical Include name.'.
      RETURN.
    ENDIF.

    " 单独误填到主程序栏的 Include 只能缩为该物理对象。两个锚点同时给出时仍检查实际归属。
    IF main_text IS NOT INITIAL AND include_text IS INITIAL.
      DATA inc TYPE progname.
      SELECT SINGLE name INTO inc FROM trdir WHERE name = main_text AND subc = 'I'.
      IF sy-subrc = 0 AND may_read_program( inc ) = abap_true.
        include_text = inc. CLEAR main_text.
        rs_result-physical_include = include_text. CLEAR rs_result-main_program.
        IF lv_object_type = 'PROG'. lv_object_type = 'INCL'. rs_result-object_type = lv_object_type. ENDIF.
      ENDIF.
    ENDIF.

    IF iv_query IS INITIAL.

      rs_result-success = abap_false.
      rs_result-message =
        'Search query is empty.'.

      RETURN.

    ENDIF.


    lv_max_results = iv_max_results.

    IF lv_max_results <= 0.
      lv_max_results = gc_default_max_result.
    ENDIF.

    IF lv_max_results > gc_hard_max_result.
      lv_max_results = gc_hard_max_result.
    ENDIF.


    lv_context_before = iv_context_before.

    IF lv_context_before < 0.
      lv_context_before = 0.
    ENDIF.

    IF lv_context_before > 20.
      lv_context_before = 20.
    ENDIF.


    lv_context_after = iv_context_after.

    IF lv_context_after < 0.
      lv_context_after = 0.
    ENDIF.

    IF lv_context_after > 20.
      lv_context_after = 20.
    ENDIF.


    " 在查询 TADIR、TRDIR 和读取源码前校验模式，一次调用只编译一次正则。
    CASE lv_search_mode.
      WHEN 'TEXT'.
        lv_compare_query = iv_query.
        IF iv_case_sensitive IS INITIAL.
          TRANSLATE lv_compare_query TO UPPER CASE.
        ENDIF.

      WHEN 'REGEX'.
        IF iv_case_sensitive IS INITIAL.
          lv_ignore_case = abap_true.
        ENDIF.
        TRY.
            CREATE OBJECT lo_regex
              EXPORTING
                pattern     = iv_query
                ignore_case = lv_ignore_case.
          CATCH cx_sy_regex INTO lx_regex_error.
            lv_error_text = lx_regex_error->get_text( ).
            rs_result-success = abap_false.
            CONCATENATE 'Invalid regular expression:' lv_error_text
              INTO rs_result-message SEPARATED BY space.
            RETURN.
        ENDTRY.

      WHEN OTHERS.
        rs_result-success = abap_false.
        rs_result-message = 'Unsupported search mode. Use TEXT or REGEX.'.
        RETURN.
    ENDCASE.

    "---------------------------------------------------------------
    " 确定要搜索的源码单元
    "---------------------------------------------------------------

    " READ_SOURCE 还能读取 FUNC、METH 等类型，搜索入口只接受下面三种。
    " 空值沿用 ALL 的行为。拒绝其余值，避免落入后面的宽范围扫描。
    IF lv_object_type <> 'ALL'
       AND lv_object_type <> 'PROG' AND lv_object_type <> 'INCL'.
      rs_result-success = abap_false.
      rs_result-message = 'Unsupported object_type. Use PROG, INCL or ALL.'.
      RETURN.
    ENDIF.

    CASE lv_scope.
      WHEN 'ALL'.
        " 空范围表表示不限制名称。
      WHEN 'Z' OR 'Y'.
        ls_name_range-sign = 'I'.
        ls_name_range-option = 'CP'.
        CONCATENATE lv_scope '*' INTO ls_name_range-low.
        APPEND ls_name_range TO lt_name_range.
      WHEN 'CUSTOMER'.
        ls_name_range-sign = 'I'.
        ls_name_range-option = 'CP'.
        ls_name_range-low = 'Z*'.
        APPEND ls_name_range TO lt_name_range.
        ls_name_range-low = 'Y*'.
        APPEND ls_name_range TO lt_name_range.
      WHEN OTHERS.
        " 错误值要由调用方纠正。此处尚未访问 TADIR、TRDIR 或源码。
        rs_result-success = abap_false.
        rs_result-message = 'Unsupported scope. Use CUSTOMER, Z, Y or ALL.'.
        RETURN.
    ENDCASE.

    " 提前筛选两个直接候选查询。ALL 的空范围不限制类型；PROG 沿用非 Include 的定义。
    IF lv_object_type <> 'ALL'.
      ls_subc-sign = 'I'.
      ls_subc-low = 'I'.
      IF lv_object_type = 'INCL'.
        ls_subc-option = 'EQ'.
      ELSE.
        ls_subc-option = 'NE'.
      ENDIF.
      APPEND ls_subc TO lt_subc_range.
    ENDIF.
    IF iv_package IS NOT INITIAL.
      lv_package = lv_package_text.
      IF lv_package IS INITIAL OR lv_package <> lv_package_text.
        rs_result-success = abap_false.
        rs_result-message = 'Invalid package name.'.
        RETURN.
      ENDIF.
    ENDIF.

    IF scoped = abap_true.
      lt_programs = scoped_search_programs( iv_main = CONV #( main_text )
                                            iv_include = CONV #( include_text ) ).
      IF lt_programs IS INITIAL.
        rs_result-success = abap_false.
        rs_result-stop_reason = 'ANCHOR_NOT_AVAILABLE'.
        rs_result-message = 'The source anchor is unavailable in the requested program context.'.
        RETURN.
      ENDIF.
    ELSEIF iv_package IS INITIAL.
      SELECT name subc
        INTO TABLE lt_programs
        FROM trdir
        WHERE name IN lt_name_range AND subc IN lt_subc_range.
    ELSE.
      " 有独立 R3TR PROG 登记的 Include，按该登记的包筛选。
      SELECT p~name p~subc
        INTO TABLE lt_programs
        FROM tadir AS d INNER JOIN trdir AS p
          ON p~name = d~obj_name
        WHERE d~pgmid    = 'R3TR'
          AND d~object   = 'PROG'
          AND d~devclass = lv_package
          AND p~name IN lt_name_range AND p~subc IN lt_subc_range.
    ENDIF.


    IF scoped IS INITIAL AND lv_object_type <> 'PROG'.
      " 无包 ALL 已覆盖全部物理名称；Z/Y 范围还需按函数组归属补齐。
      IF lv_package IS NOT INITIAL OR lt_name_range IS NOT INITIAL.
        me->add_fugr_includes(
          EXPORTING iv_package = lv_package it_name_range = lt_name_range
          CHANGING ct_programs = lt_programs ).
      ENDIF.
      IF lv_package IS NOT INITIAL.
        me->add_package_method_includes(
          EXPORTING iv_package = lv_package it_name_range = lt_name_range
          CHANGING ct_programs = lt_programs ).
      ENDIF.
    ENDIF.

    SORT lt_programs BY name.
    DELETE ADJACENT DUPLICATES FROM lt_programs COMPARING name.


    "---------------------------------------------------------------
    " 逐个读取源码并保留物理行号
    "---------------------------------------------------------------

    LOOP AT lt_programs INTO ls_program.
      CHECK zcl_ai_tool_search_sap_docs=>is_private_source( CONV string( ls_program-name ) ) = abap_false.
      CHECK ls_program-name <> 'ZCL_LLM_CLIENT_DEEPSEEK' AND ls_program-name NP 'ZCL_LLM_CLIENT_DEEPSEEK=*'.
      IF scoped = abap_true.
        CHECK ls_program-subc IN lt_subc_range.
        DATA(owner) = visible_program_owner( ls_program-name ).
        IF owner-object IS INITIAL OR owner-delflag IS NOT INITIAL.
          ADD 1 TO rs_result-unavailable_objects.
          CONTINUE.
        ENDIF.
        CHECK lv_package IS INITIAL OR owner-devclass = lv_package.
        CHECK ls_program-name IN lt_name_range OR owner-obj_name IN lt_name_range.
      ENDIF.
      " 到这里才算一个符合对象类型的候选。仅当仍有候选待扫描时才标记截断。
      IF rs_result-scanned_objects >= lv_scan_limit.
        rs_result-truncated = abap_true.
        rs_result-stop_reason = 'SCAN_LIMIT'.
        rs_result-message = 'Source scan limit reached. Search coverage is incomplete.'.
        RETURN.
      ENDIF.

      rs_result-scanned_objects =
        rs_result-scanned_objects + 1.


      CLEAR lt_source.


      READ REPORT ls_program-name INTO lt_source STATE 'A'.
      IF sy-subrc <> 0.
        ADD 1 TO rs_result-failed_objects.
        CONTINUE.
      ENDIF.
      ADD 1 TO rs_result-read_objects.


      CLEAR lv_line_number.


      LOOP AT lt_source INTO lv_line.

        lv_line_number =
          lv_line_number + 1.


        IF lv_search_mode = 'TEXT'.
          " 文本模式沿用原有比较方式。结果中仍保存未经转换的源码原文。
          lv_compare_line = lv_line.
          IF iv_case_sensitive IS INITIAL.
            TRANSLATE lv_compare_line TO UPPER CASE.
          ENDIF.
          FIND lv_compare_query IN lv_compare_line.
          IF sy-subrc <> 0.
            CONTINUE.
          ENDIF.
        ELSE.
          " 正则使用编译时指定的大小写选项，始终对原始源码行做匹配。
          TRY.
              FIND REGEX lo_regex IN lv_line.
              IF sy-subrc <> 0.
                CONTINUE.
              ENDIF.
            CATCH cx_sy_matcher INTO lx_regex_error.
              " 例如表达式对某行过于复杂：保留已扫描数，清除不完整的命中。
              CLEAR: rs_result-matches, rs_result-match_count,
                     rs_result-truncated.
              rs_result-success = abap_false.
              lv_error_text = lx_regex_error->get_text( ).
              CONCATENATE 'Regular expression match failed:' lv_error_text
                INTO rs_result-message SEPARATED BY space.
              RETURN.
          ENDTRY.
        ENDIF.

        " 只有找到额外的命中行才确认结果超限。恰好返回 N 条时继续查找。
        " 第 N+1 条不构造上下文、不加入结果，match_count 始终是已返回条数。
        IF rs_result-match_count >= lv_max_results.
          rs_result-truncated = abap_true.
          rs_result-stop_reason = 'RESULT_LIMIT'.
          rs_result-message = 'Result limit reached. Additional matching lines exist.'.
          RETURN.
        ENDIF.

        CLEAR ls_match.


        IF ls_program-subc = 'I'.

          ls_match-object_type = 'INCL'.

        ELSE.

          ls_match-object_type = 'PROG'.

        ENDIF.


        ls_match-object_name =
          ls_program-name.

        ls_match-include_name =
          ls_program-name.

        ls_match-line_number =
          lv_line_number.

        ls_match-read_source_args = VALUE #( object_type = ls_match-object_type object_name = ls_match-object_name
          start_line = nmax( val1 = 1 val2 = lv_line_number - 8 )
          end_line = nmin( val1 = lines( lt_source ) val2 = lv_line_number + 8 ) max_lines = 17 ).
        ls_match-source_line =
          lv_line.


        ls_match-context =
          me->source_context(
            it_source = lt_source
            iv_match_line = lv_line_number
            iv_before = lv_context_before
            iv_after = lv_context_after ).


        APPEND ls_match
          TO rs_result-matches.


        rs_result-match_count =
          rs_result-match_count + 1.



      ENDLOOP.



    ENDLOOP.


    "---------------------------------------------------------------
    " 汇总本次搜索结果
    "---------------------------------------------------------------

    IF rs_result-failed_objects > 0 OR rs_result-unavailable_objects > 0.
      rs_result-stop_reason = 'READ_FAILURES'.
      rs_result-message = 'Search coverage is incomplete. Unavailable candidates were not scanned; failed objects failed during reading.'.
      RETURN.
    ENDIF.
    rs_result-stop_reason = 'COMPLETE'.
    IF rs_result-match_count = 0.

      rs_result-message =
        'No matching source code found.'.

    ELSE.

      data lc_count type char10 .
      lc_count = rs_result-match_count .

      CONCATENATE
        'Search completed. Matches:'
        lc_count
        INTO rs_result-message
        SEPARATED BY space.

    ENDIF.

  ENDMETHOD.


  METHOD slice_source.

    DATA:
      lv_total TYPE i,
      lv_start TYPE i,
      lv_end TYPE i,
      lv_max TYPE i,
      lv_index TYPE i,
      lv_line TYPE string,
      lv_line_no TYPE char50,
      lv_piece TYPE string.


    CLEAR:
      ev_start_line,
      ev_end_line,
      ev_returned_lines,
      ev_truncated,
      ev_next_start_line,
      ev_source.


    DESCRIBE TABLE it_source LINES lv_total.


    IF lv_total = 0.

      RETURN.

    ENDIF.


    lv_start = iv_start_line.

    IF lv_start <= 0.
      lv_start = 1.
    ENDIF.


    lv_end = iv_end_line.

    IF lv_end <= 0.

      lv_end = lv_total.

    ENDIF.


    IF lv_end > lv_total.

      lv_end = lv_total.

    ENDIF.


    IF lv_end < lv_start.

      lv_end = lv_start.

    ENDIF.


    lv_max = iv_max_lines.

    IF lv_max <= 0.

      lv_max = gc_default_max_lines.

    ENDIF.


    IF lv_max > gc_hard_max_lines.

      lv_max = gc_hard_max_lines.

    ENDIF.


    IF lv_end - lv_start + 1 > lv_max.

      " 只有页长限制截断了请求范围才给出下一页；由调用方沿用原 end_line。
      lv_end = lv_start + ( lv_max - 1 ).
      ev_next_start_line = lv_end + 1.

    ENDIF.


    ev_start_line = lv_start.
    ev_end_line   = lv_end.


    LOOP AT it_source INTO lv_line
      FROM lv_start TO lv_end.

      lv_index = sy-tabix.

      WRITE lv_index TO lv_line_no NO-GROUPING.

      CONDENSE lv_line_no.


      CONCATENATE
        lv_line_no
        '|'
        lv_line
        INTO lv_piece
        SEPARATED BY space.


      IF ev_source IS INITIAL.

        ev_source = lv_piece.

      ELSE.

        CONCATENATE
          ev_source
          lv_piece
          INTO ev_source
          SEPARATED BY cl_abap_char_utilities=>newline.

      ENDIF.


      ev_returned_lines =
        ev_returned_lines + 1.

    ENDLOOP.


    IF ev_end_line < lv_total.

      ev_truncated = abap_true.

    ENDIF.

  ENDMETHOD.


  METHOD source_context.

    DATA:
      lv_total TYPE i,
      lv_from TYPE i,
      lv_to TYPE i,
      lv_idx TYPE i,
      lv_line TYPE string,
      lv_line_no TYPE char50,
      lv_piece TYPE string.


    CLEAR rv_context.


    DESCRIBE TABLE it_source LINES lv_total.


    IF lv_total = 0.
      RETURN.
    ENDIF.


    lv_from =
      iv_match_line - iv_before.

    IF lv_from < 1.
      lv_from = 1.
    ENDIF.


    lv_to =
      iv_match_line + iv_after.

    IF lv_to > lv_total.
      lv_to = lv_total.
    ENDIF.


    LOOP AT it_source INTO lv_line
      FROM lv_from TO lv_to.

      lv_idx = sy-tabix.

      WRITE lv_idx TO lv_line_no NO-GROUPING.

      CONDENSE lv_line_no.


      IF lv_idx = iv_match_line.

        CONCATENATE
          '>>'
          lv_line_no
          '|'
          lv_line
          INTO lv_piece
          SEPARATED BY space.

      ELSE.

        CONCATENATE
          '  '
          lv_line_no
          '|'
          lv_line
          INTO lv_piece
          SEPARATED BY space.

      ENDIF.


      IF rv_context IS INITIAL.

        rv_context = lv_piece.

      ELSE.

        CONCATENATE
          rv_context
          lv_piece
          INTO rv_context
          SEPARATED BY cl_abap_char_utilities=>newline.

      ENDIF.

    ENDLOOP.

  ENDMETHOD.
ENDCLASS.
