"! Test double for the authority check
CLASS ltd_authority DEFINITION FINAL FOR TESTING.
  PUBLIC SECTION.
    INTERFACES zif_12_05_authority.
    METHODS constructor IMPORTING iv_allowed TYPE abap_bool.
  PRIVATE SECTION.
    DATA mv_allowed TYPE abap_bool.
ENDCLASS.

CLASS ltd_authority IMPLEMENTATION.
  METHOD constructor.
    mv_allowed = iv_allowed.
  ENDMETHOD.
  METHOD zif_12_05_authority~can_display_revenue.
    rv_allowed = mv_allowed.
  ENDMETHOD.
  METHOD zif_12_05_authority~can_change_bookings.
    rv_allowed = mv_allowed.
  ENDMETHOD.
ENDCLASS.


"! Write operations against test doubles of the tables (the real data is never touched)
CLASS ltc_booking_service DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    CLASS-DATA go_environment TYPE REF TO if_osql_test_environment.
    DATA mo_cut     TYPE REF TO zcl_12_02_booking_service.
    DATA ms_booking TYPE ztb_12_01_book.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.

    METHODS create_occupies_a_seat  FOR TESTING RAISING cx_static_check.
    METHODS full_flight_is_rejected FOR TESTING.
    METHODS no_authorization        FOR TESTING.
    METHODS cancel_frees_the_seat   FOR TESTING RAISING cx_static_check.
    METHODS duplicates_are_skipped  FOR TESTING.

    METHODS occupied_seats
      RETURNING VALUE(rv_seats) TYPE i.
ENDCLASS.

CLASS ltc_booking_service IMPLEMENTATION.

  METHOD class_setup.
    go_environment = cl_osql_test_environment=>create(
      i_dependency_list = VALUE #( ( 'ZTB_12_01_BOOK' ) ( 'ZTB_12_01_FLIGHT' ) ( 'ZTB_12_01_LOG' ) ) ).
  ENDMETHOD.

  METHOD class_teardown.
    go_environment->destroy( ).
  ENDMETHOD.

  METHOD setup.
    go_environment->clear_doubles( ).
    DATA(lt_flights) = VALUE zcl_12_02_data_generator=>tt_flights(
      ( carrier_id = 'IB' connection_id = '0001' flight_date = '20270101' seats_max = 2 seats_occupied = 0 ) ).
    go_environment->insert_test_data( lt_flights ).

    ms_booking = VALUE #( carrier_id = 'IB' connection_id = '0001' flight_date = '20270101'
                          booking_id = '00000001' customer_id = '000001' travel_class = 'Y' status = 'N' ).
    mo_cut = NEW #( NEW ltd_authority( abap_true ) ).
  ENDMETHOD.

  METHOD occupied_seats.
    SELECT SINGLE FROM ztb_12_01_flight FIELDS seats_occupied
      WHERE carrier_id = 'IB' AND connection_id = '0001' AND flight_date = '20270101'
      INTO @rv_seats.
  ENDMETHOD.

  METHOD create_occupies_a_seat.
    mo_cut->create_booking( ms_booking ).

    cl_abap_unit_assert=>assert_equals( exp = 1 act = occupied_seats( ) ).
    SELECT COUNT(*) FROM ztb_12_01_log WHERE booking_id = '00000001' AND action = 'CREATE' INTO @DATA(lv_logs).
    cl_abap_unit_assert=>assert_equals( exp = 1 act = lv_logs ).
  ENDMETHOD.

  METHOD full_flight_is_rejected.
    UPDATE ztb_12_01_flight SET seats_occupied = 2 WHERE carrier_id = 'IB'.
    TRY.
        mo_cut->create_booking( ms_booking ).
        cl_abap_unit_assert=>fail( `A full flight must reject the booking` ).
      CATCH zcx_12_02_flight_error INTO DATA(lx_error).
        cl_abap_unit_assert=>assert_char_cp( act = lx_error->get_text( ) exp = `*full*` ).
    ENDTRY.
  ENDMETHOD.

  METHOD no_authorization.
    mo_cut = NEW #( NEW ltd_authority( abap_false ) ).
    TRY.
        mo_cut->create_booking( ms_booking ).
        cl_abap_unit_assert=>fail( `Without ACTVT 02 the booking must be rejected` ).
      CATCH zcx_12_02_flight_error INTO DATA(lx_error).
        cl_abap_unit_assert=>assert_char_cp( act = lx_error->get_text( ) exp = `*ACTVT 02*` ).
    ENDTRY.
    " The test double is empty except for what this test inserted
    SELECT COUNT(*) FROM ztb_12_01_book INTO @DATA(lv_bookings). "#EC CI_NOWHERE
    cl_abap_unit_assert=>assert_equals( exp = 0 act = lv_bookings msg = `Nothing may be written` ).
  ENDMETHOD.

  METHOD cancel_frees_the_seat.
    mo_cut->create_booking( ms_booking ).
    mo_cut->cancel_booking( iv_carrier_id    = ms_booking-carrier_id
                            iv_connection_id = ms_booking-connection_id
                            iv_flight_date   = ms_booking-flight_date
                            iv_booking_id    = ms_booking-booking_id ).

    cl_abap_unit_assert=>assert_equals( exp = 0 act = occupied_seats( ) ).
    SELECT SINGLE FROM ztb_12_01_book FIELDS status WHERE booking_id = '00000001' INTO @DATA(lv_status).
    cl_abap_unit_assert=>assert_equals( exp = 'X' act = lv_status ).
  ENDMETHOD.

  METHOD duplicates_are_skipped.
    go_environment->insert_test_data( VALUE zcl_12_02_booking_service=>tt_bookings( ( ms_booking ) ) ).

    mo_cut->import_bookings( EXPORTING it_bookings   = VALUE #( ( ms_booking )
                                                                ( VALUE #( BASE ms_booking booking_id = '00000002' ) ) )
                             IMPORTING ev_inserted   = DATA(lv_inserted)
                                       ev_duplicates = DATA(lv_duplicates) ).

    cl_abap_unit_assert=>assert_equals( exp = 1 act = lv_inserted ).
    cl_abap_unit_assert=>assert_equals( exp = 1 act = lv_duplicates ).
  ENDMETHOD.

ENDCLASS.
