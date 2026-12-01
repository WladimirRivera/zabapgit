"! Test double for the authority check
CLASS ltd_authority DEFINITION FINAL FOR TESTING.
  PUBLIC SECTION.
    INTERFACES zif_12_05_authority.
ENDCLASS.

CLASS ltd_authority IMPLEMENTATION.
  METHOD zif_12_05_authority~can_display_revenue.
    rv_allowed = abap_true.
  ENDMETHOD.
  METHOD zif_12_05_authority~can_change_bookings.
    rv_allowed = abap_true.
  ENDMETHOD.
ENDCLASS.


"! ABAP SQL against test doubles with a small data set calculated by hand
CLASS ltc_flight_queries DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    CLASS-DATA go_environment TYPE REF TO if_osql_test_environment.
    DATA mo_cut TYPE REF TO zcl_12_03_flight_queries.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.

    METHODS top_route_first          FOR TESTING.
    METHODS airports_no_departures   FOR TESTING.
    METHODS customers_no_bookings    FOR TESTING.
    METHODS invalid_sort_is_rejected FOR TESTING.
    METHODS flights_by_city_pattern  FOR TESTING RAISING cx_static_check.
ENDCLASS.

CLASS ltc_flight_queries IMPLEMENTATION.

  METHOD class_setup.
    go_environment = cl_osql_test_environment=>create(
      i_dependency_list = VALUE #( ( 'ZTB_12_01_FLIGHT' ) ( 'ZTB_12_01_CONN' ) ( 'ZTB_12_01_AIRP' )
                                   ( 'ZTB_12_01_CUST' )   ( 'ZTB_12_01_BOOK' ) ) ).
  ENDMETHOD.

  METHOD class_teardown.
    go_environment->destroy( ).
  ENDMETHOD.

  METHOD setup.
    go_environment->clear_doubles( ).

    go_environment->insert_test_data( VALUE zcl_12_02_data_generator=>tt_airports(
      ( airport_id = 'MAD' city = 'Madrid' )
      ( airport_id = 'BOG' city = 'Bogota' )
      ( airport_id = 'LIM' city = 'Lima' ) ) ).
    go_environment->insert_test_data( VALUE zcl_12_02_data_generator=>tt_connections(
      distance_unit = 'KM'
      ( carrier_id = 'IB' connection_id = '0001' airport_from = 'MAD' airport_to = 'BOG' distance = 8030 )
      ( carrier_id = 'AV' connection_id = '0002' airport_from = 'BOG' airport_to = 'MAD' distance = 8030 ) ) ).
    go_environment->insert_test_data( VALUE zcl_12_02_data_generator=>tt_flights(
      ( carrier_id = 'IB' connection_id = '0001' flight_date = '20990101' seats_max = 100 seats_occupied = 50 )
      ( carrier_id = 'IB' connection_id = '0001' flight_date = '20990108' seats_max = 100 seats_occupied = 70 )
      ( carrier_id = 'AV' connection_id = '0002' flight_date = '20990101' seats_max = 200 seats_occupied = 190 ) ) ).
    go_environment->insert_test_data( VALUE zcl_12_02_data_generator=>tt_customers(
      ( customer_id = '000001' first_name = 'Ana' last_name = 'Garcia' )
      ( customer_id = '000002' first_name = 'Luis' last_name = 'Lopez' ) ) ).
    go_environment->insert_test_data( VALUE zcl_12_02_data_generator=>tt_bookings(
      ( carrier_id = 'IB' connection_id = '0001' flight_date = '20990101' booking_id = '00000001' customer_id = '000001' ) ) ).

    mo_cut = NEW #( NEW ltd_authority( ) ).
  ENDMETHOD.

  METHOD top_route_first.
    DATA(lt_routes) = mo_cut->get_top_routes( iv_top = 5 ).

    cl_abap_unit_assert=>assert_equals( exp = 2 act = lines( lt_routes ) ).
    " AV 0002: 190 / 200 = 95.00 %, IB 0001: 120 / 200 = 60.00 %
    cl_abap_unit_assert=>assert_equals( exp = 'AV'    act = lt_routes[ 1 ]-carrier_id ).
    cl_abap_unit_assert=>assert_equals( exp = '95.00' act = lt_routes[ 1 ]-occupancy_percent ).
    cl_abap_unit_assert=>assert_equals( exp = '60.00' act = lt_routes[ 2 ]-occupancy_percent ).
    cl_abap_unit_assert=>assert_equals( exp = 2       act = lt_routes[ 2 ]-flights ).
  ENDMETHOD.

  METHOD airports_no_departures.
    DATA(lt_sets) = mo_cut->get_airport_sets( ).

    DATA(lt_no_departures) = VALUE string_table( FOR ls_set IN lt_sets WHERE ( set_name = 'NO DEPARTURES' )
                                                 ( CONV string( ls_set-airport_id ) ) ).
    cl_abap_unit_assert=>assert_equals( exp = VALUE string_table( ( `LIM` ) ) act = lt_no_departures ).
  ENDMETHOD.

  METHOD customers_no_bookings.
    DATA(lt_customers) = mo_cut->get_customers_no_bookings( ).

    cl_abap_unit_assert=>assert_equals( exp = 1          act = lines( lt_customers ) ).
    cl_abap_unit_assert=>assert_equals( exp = 'Luis LOPEZ' act = lt_customers[ 1 ]-full_name ).
  ENDMETHOD.

  METHOD invalid_sort_is_rejected.
    TRY.
        mo_cut->get_flights( iv_sort_by = `PRICE; DELETE FROM ztb_12_01_book` ).
        cl_abap_unit_assert=>fail( `A sort field outside the whitelist must raise an exception` ).
      CATCH zcx_12_02_flight_error INTO DATA(lx_error).
        cl_abap_unit_assert=>assert_char_cp( act = lx_error->get_text( ) exp = `*not allowed*` ).
    ENDTRY.
  ENDMETHOD.

  METHOD flights_by_city_pattern.
    DATA(lt_flights) = mo_cut->get_flights( iv_key_date     = '20990101'
                                            iv_city_pattern = `Bog*`
                                            iv_sort_by      = `OCCUPANCY_PERCENT` ).

    cl_abap_unit_assert=>assert_equals( exp = 3      act = lines( lt_flights ) ).
    cl_abap_unit_assert=>assert_equals( exp = 'FULL' act = lt_flights[ 1 ]-occupancy_band ).
    cl_abap_unit_assert=>assert_equals( exp = 'HIGH' act = lt_flights[ 2 ]-occupancy_band ).
    cl_abap_unit_assert=>assert_equals( exp = 7      act = lt_flights[ 2 ]-days_to_departure ).
  ENDMETHOD.

ENDCLASS.
