"! Pure ABAP logic: no database access needed
CLASS ltc_booking_stats DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS occupancy_bands        FOR TESTING.
    METHODS invalid_email_masked   FOR TESTING.
    METHODS carrier_report_is_deep FOR TESTING.
    METHODS exact_refuses_rounding FOR TESTING.
    METHODS local_time_to_utc      FOR TESTING.
ENDCLASS.

CLASS ltc_booking_stats IMPLEMENTATION.

  METHOD occupancy_bands.
    cl_abap_unit_assert=>assert_equals( exp = zcl_12_04_booking_stats=>ok
                                        act = zcl_12_04_booking_stats=>classify_occupancy( '69.99' ) ).
    cl_abap_unit_assert=>assert_equals( exp = zcl_12_04_booking_stats=>high
                                        act = zcl_12_04_booking_stats=>classify_occupancy( 70 ) ).
    cl_abap_unit_assert=>assert_equals( exp = zcl_12_04_booking_stats=>full
                                        act = zcl_12_04_booking_stats=>classify_occupancy( 95 ) ).
  ENDMETHOD.

  METHOD invalid_email_masked.
    DATA(lt_checks) = zcl_12_04_booking_stats=>check_customers( VALUE #(
      ( customer_id = '000009' first_name = 'Ana' last_name = 'Garcia' email = 'ana.garcia#mail.com' )
      ( customer_id = '000010' first_name = 'Luis' last_name = 'Lopez' email = 'luis@mail.com' ) ) ).

    cl_abap_unit_assert=>assert_equals( exp = 1 act = lines( lt_checks ) msg = `Only the invalid address` ).
    cl_abap_unit_assert=>assert_equals( exp = `9`                     act = lt_checks[ 1 ]-customer ).
    cl_abap_unit_assert=>assert_equals( exp = `Ana GARCIA`            act = lt_checks[ 1 ]-full_name ).
    cl_abap_unit_assert=>assert_equals( exp = `mail.com`              act = lt_checks[ 1 ]-domain ).
    cl_abap_unit_assert=>assert_equals( exp = `a*********#mail.com`   act = lt_checks[ 1 ]-masked ).
  ENDMETHOD.

  METHOD carrier_report_is_deep.
    DATA(lt_reports) = zcl_12_04_booking_stats=>build_carrier_report(
      it_flights  = VALUE #( ( carrier_id = 'IB' connection_id = '0001' )
                             ( carrier_id = 'AV' connection_id = '0002' )
                             ( carrier_id = 'IB' connection_id = '0003' ) )
      it_carriers = VALUE #( ( carrier_id = 'IB' name = 'Iberia' ) ) ).

    cl_abap_unit_assert=>assert_equals( exp = 2        act = lines( lt_reports ) ).
    cl_abap_unit_assert=>assert_equals( exp = 'AV'     act = lt_reports[ 1 ]-carrier_id ).
    cl_abap_unit_assert=>assert_initial( act = lt_reports[ 1 ]-carrier_name msg = `Unknown airline: empty name` ).
    cl_abap_unit_assert=>assert_equals( exp = 'Iberia' act = lt_reports[ 2 ]-carrier_name ).
    cl_abap_unit_assert=>assert_equals( exp = 2        act = lines( lt_reports[ 2 ]-flights ) ).
  ENDMETHOD.

  METHOD exact_refuses_rounding.
    cl_abap_unit_assert=>assert_equals( exp = 153 act = zcl_12_04_booking_stats=>to_exact_integer( 153 ) ).
    TRY.
        zcl_12_04_booking_stats=>to_exact_integer( '153.125' ).
        cl_abap_unit_assert=>fail( `EXACT must refuse to round 153.125` ).
      CATCH cx_sy_conversion_rounding ##NO_HANDLER.
    ENDTRY.
  ENDMETHOD.

  METHOD local_time_to_utc.
    " Madrid in winter is UTC+1: 07:00 local = 06:00 UTC
    DATA(lv_utc) = zcl_12_04_booking_stats=>to_utc( iv_date = '20270115' iv_time = '070000' iv_time_zone = `CET` ).
    cl_abap_unit_assert=>assert_equals( exp = CONV utclong( `2027-01-15 06:00:00` ) act = lv_utc ).
  ENDMETHOD.

ENDCLASS.
