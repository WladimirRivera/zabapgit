"! <p class="shorttext synchronized">Final project: ABAP processing (classes 2-5)</p>
"! What is NOT done in the database: internal tables, constructor expressions,
"! strings and regular expressions, time stamps and exact calculations.
CLASS zcl_12_04_booking_stats DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    TYPES:
      BEGIN OF ENUM ty_band,
        ok,
        high,
        full,
      END OF ENUM ty_band,

      BEGIN OF ty_booking_mix,
        carrier_id    TYPE zde_12_01_carrier_id,
        travel_class  TYPE zde_12_01_travel_class,
        bookings      TYPE i,
        share_percent TYPE p LENGTH 5 DECIMALS 1,
      END OF ty_booking_mix,
      tt_booking_mix TYPE STANDARD TABLE OF ty_booking_mix WITH EMPTY KEY,

      BEGIN OF ty_class_total,
        travel_class TYPE zde_12_01_travel_class,
        bookings     TYPE i,
      END OF ty_class_total,
      "! COLLECT needs a key: the travel class; the numeric rest is summed up
      tt_class_totals TYPE STANDARD TABLE OF ty_class_total WITH NON-UNIQUE KEY travel_class,

      tt_carrier_reports TYPE STANDARD TABLE OF zst_12_01_carrier_report WITH EMPTY KEY,
      tt_carriers        TYPE STANDARD TABLE OF ztb_12_01_carr WITH EMPTY KEY,
      tt_customers       TYPE STANDARD TABLE OF ztb_12_01_cust WITH EMPTY KEY,

      BEGIN OF ty_customer_check,
        customer    TYPE string,
        full_name   TYPE string,
        email       TYPE string,
        domain      TYPE string,
        masked      TYPE string,
        valid_email TYPE abap_bool,
      END OF ty_customer_check,
      tt_customer_checks TYPE STANDARD TABLE OF ty_customer_check WITH EMPTY KEY.

    "! Occupancy band as enumeration (same rule as the CASE in ZCL_12_03_FLIGHT_QUERIES)
    CLASS-METHODS classify_occupancy
      IMPORTING iv_percent     TYPE decfloat34
      RETURNING VALUE(rv_band) TYPE ty_band.

    "! Share of each travel class per airline: secondary key, FILTER, GROUP BY, REDUCE
    METHODS get_booking_mix
      IMPORTING iv_from_date  TYPE d OPTIONAL
      RETURNING VALUE(rt_mix) TYPE tt_booking_mix.

    "! Active bookings per travel class: COLLECT
    METHODS get_class_totals
      IMPORTING iv_from_date     TYPE d OPTIONAL
      RETURNING VALUE(rt_totals) TYPE tt_class_totals.

    "! Deep structure: one line per airline with its flights (VALUE ... FOR GROUPS ... LET)
    CLASS-METHODS build_carrier_report
      IMPORTING it_flights        TYPE ztt_12_01_flight_info
                it_carriers       TYPE tt_carriers
      RETURNING VALUE(rt_reports) TYPE tt_carrier_reports.

    "! String processing of the customer master data (only invalid ones if requested)
    CLASS-METHODS check_customers
      IMPORTING it_customers     TYPE tt_customers
                iv_only_invalid  TYPE abap_bool DEFAULT abap_true
      RETURNING VALUE(rt_checks) TYPE tt_customer_checks.

    CLASS-METHODS is_valid_email
      IMPORTING iv_email        TYPE csequence
      RETURNING VALUE(rv_valid) TYPE abap_bool.

    "! Local departure date and time of an airport -> UTC time stamp
    CLASS-METHODS to_utc
      IMPORTING iv_date       TYPE d
                iv_time       TYPE t
                iv_time_zone  TYPE csequence
      RETURNING VALUE(rv_utc) TYPE utclong.

    "! EXACT raises an exception instead of rounding silently
    CLASS-METHODS to_exact_integer
      IMPORTING iv_value          TYPE decfloat34
      RETURNING VALUE(rv_integer) TYPE i
      RAISING   cx_sy_conversion_rounding.

  PRIVATE SECTION.
    TYPES:
      BEGIN OF ty_booking,
        carrier_id   TYPE zde_12_01_carrier_id,
        travel_class TYPE zde_12_01_travel_class,
        status       TYPE zde_12_01_book_status,
      END OF ty_booking,
      tt_bookings TYPE STANDARD TABLE OF ty_booking WITH EMPTY KEY
                  WITH NON-UNIQUE SORTED KEY by_status COMPONENTS status.

    CONSTANTS c_cancelled TYPE zde_12_01_book_status VALUE 'X'.

    METHODS read_active_bookings
      IMPORTING iv_from_date       TYPE d
      RETURNING VALUE(rt_bookings) TYPE tt_bookings.
ENDCLASS.



CLASS zcl_12_04_booking_stats IMPLEMENTATION.

  METHOD classify_occupancy.
    rv_band = COND #( WHEN iv_percent >= 95 THEN full
                      WHEN iv_percent >= 70 THEN high
                      ELSE ok ).
  ENDMETHOD.


  METHOD read_active_bookings.
    DATA(lv_from) = COND d( WHEN iv_from_date IS INITIAL
                            THEN cl_abap_context_info=>get_system_date( )
                            ELSE iv_from_date ).
    DATA lt_all TYPE tt_bookings.

    SELECT FROM ztb_12_01_book
      FIELDS carrier_id, travel_class, status
      WHERE flight_date >= @lv_from
      INTO CORRESPONDING FIELDS OF TABLE @lt_all.

    " FILTER through the secondary key: drop the cancelled bookings
    rt_bookings = FILTER #( lt_all USING KEY by_status EXCEPT WHERE status = c_cancelled ).
  ENDMETHOD.


  METHOD get_booking_mix.
    TYPES: BEGIN OF ty_carrier_total,
             carrier_id TYPE zde_12_01_carrier_id,
             bookings   TYPE i,
           END OF ty_carrier_total.
    DATA lt_totals TYPE HASHED TABLE OF ty_carrier_total WITH UNIQUE KEY carrier_id.

    DATA(lt_active) = read_active_bookings( iv_from_date ).

    " Totals per airline (hashed table: one key access per group below)
    LOOP AT lt_active INTO DATA(ls_active)
         GROUP BY ls_active-carrier_id INTO DATA(lv_carrier).
      INSERT VALUE #( carrier_id = lv_carrier
                      bookings   = REDUCE i( INIT n = 0 FOR ls_member IN GROUP lv_carrier NEXT n = n + 1 ) )
             INTO TABLE lt_totals.
    ENDLOOP.

    LOOP AT lt_active INTO ls_active
         GROUP BY ( carrier = ls_active-carrier_id
                    class   = ls_active-travel_class
                    size    = GROUP SIZE )
         ASCENDING
         INTO DATA(ls_group).
      APPEND VALUE #( carrier_id    = ls_group-carrier
                      travel_class  = ls_group-class
                      bookings      = ls_group-size
                      share_percent = ls_group-size * 100 / lt_totals[ carrier_id = ls_group-carrier ]-bookings )
             TO rt_mix.
    ENDLOOP.
  ENDMETHOD.


  METHOD get_class_totals.
    " COLLECT adds the numeric fields of lines with the same non-numeric fields
    LOOP AT read_active_bookings( iv_from_date ) INTO DATA(ls_booking).
      COLLECT VALUE ty_class_total( travel_class = ls_booking-travel_class bookings = 1 ) INTO rt_totals.
    ENDLOOP.
    SORT rt_totals BY bookings DESCENDING.
  ENDMETHOD.


  METHOD build_carrier_report.
    rt_reports = VALUE #(
      FOR GROUPS lv_carrier OF ls_flight IN it_flights GROUP BY ls_flight-carrier_id ASCENDING
      LET lv_name = VALUE #( it_carriers[ carrier_id = lv_carrier ]-name OPTIONAL ) IN
      ( carrier_id   = lv_carrier
        carrier_name = lv_name
        flights      = VALUE #( FOR ls_member IN GROUP lv_carrier ( ls_member ) ) ) ).
  ENDMETHOD.


  METHOD check_customers.
    DATA lv_masked_user TYPE c LENGTH 40.
    DATA lv_full_name   TYPE string.

    LOOP AT it_customers INTO DATA(ls_customer).
      DATA(lv_email) = condense( CONV string( ls_customer-email ) ).
      DATA(lv_valid) = is_valid_email( lv_email ).
      IF iv_only_invalid = abap_true AND lv_valid = abap_true.
        CONTINUE.
      ENDIF.

      " SHIFT: customer number without leading zeros
      DATA(lv_customer) = CONV string( ls_customer-customer_id ).
      SHIFT lv_customer LEFT DELETING LEADING '0'.

      " CONCATENATE: first name + last name in capitals (operands must be data objects)
      DATA(lv_last_name) = to_upper( ls_customer-last_name ).
      CONCATENATE ls_customer-first_name lv_last_name INTO lv_full_name SEPARATED BY space.

      " SPLIT at @, otherwise FIND with PCRE for the part after any separator
      SPLIT lv_email AT '@' INTO DATA(lv_user) DATA(lv_domain).
      IF lv_domain IS INITIAL.
        FIND PCRE `[#;](.+)$` IN lv_email SUBMATCHES lv_domain.
        lv_user = substring_before( val = lv_email pcre = `[#;]` ).
      ENDIF.

      " OVERLAY: first letter kept, the rest replaced by * (only where the target is blank)
      lv_masked_user = substring( val = lv_user len = 1 ).
      OVERLAY lv_masked_user WITH repeat( val = `*` occ = strlen( lv_user ) ).
      DATA(lv_masked) = lv_email.
      REPLACE FIRST OCCURRENCE OF lv_user IN lv_masked WITH condense( lv_masked_user ).

      APPEND VALUE #( customer    = lv_customer
                      full_name   = lv_full_name
                      email       = lv_email
                      domain      = lv_domain
                      masked      = lv_masked
                      valid_email = lv_valid ) TO rt_checks.
    ENDLOOP.
  ENDMETHOD.


  METHOD is_valid_email.
    rv_valid = xsdbool( matches( val  = condense( iv_email )
                                 pcre = `^[\w.+-]+@[\w-]+(\.[\w-]+)+$` ) ).
  ENDMETHOD.


  METHOD to_utc.
    CONVERT DATE iv_date TIME iv_time TIME ZONE CONV tznzone( iv_time_zone ) INTO UTCLONG rv_utc.
  ENDMETHOD.


  METHOD to_exact_integer.
    rv_integer = EXACT #( iv_value ).
  ENDMETHOD.

ENDCLASS.
