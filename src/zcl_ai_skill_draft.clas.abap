CLASS zcl_ai_skill_draft DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CLASS-METHODS generate IMPORTING requirements TYPE string
      RETURNING VALUE(result) TYPE zcl_ai_skill_manager=>ty_result.
  PRIVATE SECTION.
    CLASS-METHODS anonymize CHANGING text TYPE string.
ENDCLASS.

CLASS zcl_ai_skill_draft IMPLEMENTATION.
  METHOD anonymize.
    " 将常见单据号和邮箱改成参数占位符，不把聊天历史交给生成器。
    REPLACE ALL OCCURRENCES OF REGEX '[0-9]{8,}' IN text WITH '<业务编号>'.
    REPLACE ALL OCCURRENCES OF REGEX '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
      IN text WITH '<电子邮件>'.
  ENDMETHOD.

  METHOD generate.
    DATA input TYPE string.
    input = requirements.
    SHIFT input LEFT DELETING LEADING space.
    IF input IS INITIAL OR strlen( input ) > 8000.
      result-status = 'INVALID_INPUT'.
      result-message = '请输入最多 8000 个字符的技能用途、执行步骤和回答要求。'.
      RETURN.
    ENDIF.
    anonymize( CHANGING text = input ).

    TRY.
        DATA(client) = zcl_llm_factory=>get_client( 'DEEPSEEK_LOCAL' ).
        client->clear_tools( ).
        client->set_tool_choice( zif_llm_client=>tool_choice_none ).
        DATA(names) = zcl_ai_tool_catalog=>names( ).
        client->set_system_message(
          `Generate one editable Agent Skills SKILL.md draft from the user's requirements. `
          && `Return just the file without a code fence. Start with a YAML front matter delimited by --- on its own lines. `
          && `Require name (1 to 64 characters, lowercase ASCII letters, digits and single hyphens) and description (up to 1024 characters). `
          && `Optional metadata.zai-display-name can be in the user's language. Write a Markdown body with workflow and expected output. `
          && `Include optional allowed-tools as one space-separated line only when the user requests a tool scope. `
          && `Use optional metadata.zai-first-tool only if explicitly needed. Keep it within allowed-tools when present. `
          && `Use only these registered names: ` && concat_lines_of( table = names sep = ` ` ) && `. `
          && `Convert actual order numbers, names, usernames, credentials and sensitive examples to placeholders. `
          && `Keep requirements generic. Do not run tools and do not claim to have saved or published the draft.` ).
        DATA(reply) = client->execute( user_message = input auto_add_response = abap_false auto_retries = 0 ).
        IF reply-success = abap_true AND reply-choice-message-content IS NOT INITIAL
          AND ( reply-choice-finish_reason IS INITIAL OR reply-choice-finish_reason = 'stop' ).
          DATA(markdown) = reply-choice-message-content.
          REPLACE REGEX '^[[:space:]]*```(markdown|md)?[[:space:]]*' IN markdown WITH ``.
          REPLACE REGEX '[[:space:]]+```[[:space:]]*$' IN markdown WITH ``.
          anonymize( CHANGING text = markdown ).
          result = zcl_ai_skill_manager=>inspect_file( filename = 'SKILL.md'
            content = cl_abap_codepage=>convert_to( source = markdown codepage = 'UTF-8' ) ).
          " 无效结果同样返回给用户修改，只有解析通过才进入保存确认。
          result-markdown = markdown.
          RETURN.
        ENDIF.
      CATCH cx_root.
    ENDTRY.
    result-status = 'MODEL_ERROR'.
    result-message = '未取得完整的技能草稿。可以重试或上传 SKILL.md。'.
  ENDMETHOD.
ENDCLASS.
