"! <p class="shorttext synchronized">Final project: authority checks</p>
"! Separated in an interface so that unit tests can replace the real check.
INTERFACE zif_12_05_authority
  PUBLIC.

  "! May the user display revenue amounts of this airline (ACTVT 03)?
  METHODS can_display_revenue
    IMPORTING iv_carrier_id     TYPE zde_12_01_carrier_id
    RETURNING VALUE(rv_allowed) TYPE abap_bool.

  "! May the user create or cancel bookings of this airline (ACTVT 02)?
  METHODS can_change_bookings
    IMPORTING iv_carrier_id     TYPE zde_12_01_carrier_id
    RETURNING VALUE(rv_allowed) TYPE abap_bool.

ENDINTERFACE.
