"! <p class="shorttext synchronized">Final project: prints any internal table (RTTI)</p>
"! Generic output with RTTI and field symbols (dynamic programming, class 6):
"! the columns are read from the type description of the table at runtime.
CLASS zcl_12_04_table_printer DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    "! Formats a table as text lines (header + rows); table components show their row count
    CLASS-METHODS to_text
      IMPORTING it_table        TYPE ANY TABLE
                iv_max_rows     TYPE i DEFAULT 0
      RETURNING VALUE(rt_lines) TYPE string_table.

  PRIVATE SECTION.
    CLASS-METHODS value_to_text
      IMPORTING iv_value       TYPE any
      RETURNING VALUE(rv_text) TYPE string.
ENDCLASS.



CLASS zcl_12_04_table_printer IMPLEMENTATION.

  METHOD to_text.
    DATA lt_widths TYPE STANDARD TABLE OF i WITH EMPTY KEY.

    DATA(lo_table) = CAST cl_abap_tabledescr( cl_abap_typedescr=>describe_by_data( it_table ) ).
    DATA(lo_line)  = CAST cl_abap_structdescr( lo_table->get_table_line_type( ) ).
    DATA(lt_columns) = lo_line->components.

    " Pass 1: column widths = longest of header and values
    lt_widths = VALUE #( FOR ls_col IN lt_columns ( strlen( ls_col-name ) ) ).
    LOOP AT it_table ASSIGNING FIELD-SYMBOL(<ls_row>).
      IF iv_max_rows > 0 AND sy-tabix > iv_max_rows.
        EXIT.
      ENDIF.
      LOOP AT lt_columns INTO DATA(ls_column).
        DATA(lv_index) = sy-tabix.
        ASSIGN COMPONENT ls_column-name OF STRUCTURE <ls_row> TO FIELD-SYMBOL(<lv_value>).
        lt_widths[ lv_index ] = nmax( val1 = lt_widths[ lv_index ]
                                      val2 = strlen( value_to_text( <lv_value> ) ) ).
      ENDLOOP.
    ENDLOOP.

    " Pass 2: header, separator and rows
    DATA(lv_header) = ``.
    LOOP AT lt_columns INTO ls_column.
      lv_index = sy-tabix.
      lv_header = |{ lv_header }{ CONV string( ls_column-name ) WIDTH = lt_widths[ lv_index ] } |.
    ENDLOOP.
    APPEND lv_header TO rt_lines.
    APPEND repeat( val = `-` occ = strlen( lv_header ) ) TO rt_lines.

    LOOP AT it_table ASSIGNING <ls_row>.
      IF iv_max_rows > 0 AND sy-tabix > iv_max_rows.
        APPEND |... { lines( it_table ) - iv_max_rows } more rows| TO rt_lines.
        EXIT.
      ENDIF.
      DATA(lv_line) = ``.
      LOOP AT lt_columns INTO ls_column.
        lv_index = sy-tabix.
        ASSIGN COMPONENT ls_column-name OF STRUCTURE <ls_row> TO <lv_value>.
        lv_line = |{ lv_line }{ value_to_text( <lv_value> ) WIDTH = lt_widths[ lv_index ] } |.
      ENDLOOP.
      APPEND lv_line TO rt_lines.
    ENDLOOP.
  ENDMETHOD.


  METHOD value_to_text.
    FIELD-SYMBOLS <lt_inner> TYPE ANY TABLE.

    DATA(lo_type) = cl_abap_typedescr=>describe_by_data( iv_value ).
    CASE lo_type->kind.
      WHEN cl_abap_typedescr=>kind_table.
        " Deep component (table inside the row): show only its size
        ASSIGN iv_value TO <lt_inner>.
        rv_text = |[{ lines( <lt_inner> ) } rows]|.
      WHEN cl_abap_typedescr=>kind_elem.
        rv_text = SWITCH #( lo_type->type_kind
                            WHEN cl_abap_typedescr=>typekind_date    THEN |{ CONV d( iv_value ) DATE = ISO }|
                            WHEN cl_abap_typedescr=>typekind_utclong THEN |{ CONV utclong( iv_value ) TIMESTAMP = ISO }|
                            ELSE condense( |{ iv_value }| ) ).
      WHEN OTHERS.
        rv_text = `?`.
    ENDCASE.
  ENDMETHOD.

ENDCLASS.
