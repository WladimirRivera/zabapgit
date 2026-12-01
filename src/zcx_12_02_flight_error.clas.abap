"! <p class="shorttext synchronized">Final project: application error</p>
CLASS zcx_12_02_flight_error DEFINITION
  PUBLIC
  INHERITING FROM cx_static_check
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    METHODS constructor
      IMPORTING iv_text   TYPE string OPTIONAL
                previous  TYPE REF TO cx_root OPTIONAL.

    METHODS get_text REDEFINITION.

  PRIVATE SECTION.
    DATA mv_text TYPE string.
ENDCLASS.



CLASS zcx_12_02_flight_error IMPLEMENTATION.

  METHOD constructor ##ADT_SUPPRESS_GENERATION.
    super->constructor( previous = previous ).
    mv_text = iv_text.
  ENDMETHOD.


  METHOD get_text.
    result = mv_text.
  ENDMETHOD.

ENDCLASS.
