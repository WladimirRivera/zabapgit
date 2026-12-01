"! <p class="shorttext synchronized">Final project: AUTHORITY-CHECK on Z_12_CARR</p>
"! Authorization object Z_12_CARR with the fields ZCARR_12 (airline) and ACTVT.
CLASS zcl_12_05_authority DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES zif_12_05_authority.

  PRIVATE SECTION.
    CONSTANTS:
      BEGIN OF c_activity,
        change  TYPE c LENGTH 2 VALUE '02',
        display TYPE c LENGTH 2 VALUE '03',
      END OF c_activity.

    METHODS check
      IMPORTING iv_carrier_id     TYPE zde_12_01_carrier_id
                iv_activity       TYPE c
      RETURNING VALUE(rv_allowed) TYPE abap_bool.
ENDCLASS.



CLASS zcl_12_05_authority IMPLEMENTATION.

  METHOD zif_12_05_authority~can_display_revenue.
    rv_allowed = check( iv_carrier_id = iv_carrier_id iv_activity = c_activity-display ).
  ENDMETHOD.


  METHOD zif_12_05_authority~can_change_bookings.
    rv_allowed = check( iv_carrier_id = iv_carrier_id iv_activity = c_activity-change ).
  ENDMETHOD.


  METHOD check.
    AUTHORITY-CHECK OBJECT 'Z_12_CARR'
      ID 'ZCARR_12' FIELD iv_carrier_id
      ID 'ACTVT'    FIELD iv_activity.
    rv_allowed = xsdbool( sy-subrc = 0 ).
  ENDMETHOD.

ENDCLASS.
