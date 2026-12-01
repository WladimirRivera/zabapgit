"! <p class="shorttext synchronized">Final project: flight cockpit console app (F9)</p>
"! Entry point of the final project "Flight occupancy and sales cockpit".
"! Run ZCL_12_02_DATA_GENERATOR once before (F9) to create the data.
"! Section titles are text symbols (TEXT-001 ... TEXT-010), so they can be translated.
CLASS zcl_12_06_flight_cockpit DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.

  PRIVATE SECTION.
    DATA mo_out     TYPE REF TO if_oo_adt_classrun_out.
    DATA mo_queries TYPE REF TO zcl_12_03_flight_queries.
    DATA mo_stats   TYPE REF TO zcl_12_04_booking_stats.
    DATA mo_service TYPE REF TO zcl_12_02_booking_service.

    METHODS write_title
      IMPORTING iv_title TYPE csequence.

    METHODS write_table
      IMPORTING it_table    TYPE ANY TABLE
                iv_max_rows TYPE i DEFAULT 0.

    METHODS show_kpis.
    METHODS show_revenue.
    METHODS show_flights.
    METHODS show_departures_utc.
    METHODS show_routes.
    METHODS show_airports.
    METHODS show_customers.
    METHODS show_dynamic_sql.
    METHODS show_internal_tables.
    METHODS show_write_operations.
ENDCLASS.



CLASS zcl_12_06_flight_cockpit IMPLEMENTATION.

  METHOD if_oo_adt_classrun~main.
    mo_out     = out.
    mo_queries = NEW #( ).
    mo_stats   = NEW #( ).
    mo_service = NEW #( ).

    out->write( |FLIGHT OCCUPANCY AND SALES COCKPIT - user { cl_abap_context_info=>get_user_technical_name( ) }, | &&
                |date { cl_abap_context_info=>get_system_date( ) DATE = ISO }| ).

    show_kpis( ).
    show_revenue( ).
    show_flights( ).
    show_departures_utc( ).
    show_routes( ).
    show_airports( ).
    show_customers( ).
    show_dynamic_sql( ).
    show_internal_tables( ).
    show_write_operations( ).
  ENDMETHOD.


  METHOD show_kpis.
    write_title( TEXT-001 ).
    DATA(lt_kpis) = mo_queries->get_carrier_kpis( ).
    write_table( lt_kpis ).

    " EXACT refuses to round: average bookings per flight is rarely an integer
    DATA(lv_bookings) = REDUCE i( INIT n = 0 FOR ls_kpi IN lt_kpis NEXT n = n + ls_kpi-bookings ).
    DATA(lv_flights)  = REDUCE i( INIT n = 0 FOR ls_kpi IN lt_kpis NEXT n = n + ls_kpi-flights ).
    DATA(lv_average)  = CONV decfloat34( lv_bookings / lv_flights ).
    TRY.
        mo_out->write( |Bookings per flight (EXACT): { zcl_12_04_booking_stats=>to_exact_integer( lv_average ) }| ).
      CATCH cx_sy_conversion_rounding.
        mo_out->write( |Bookings per flight: EXACT refused { lv_average }, | &&
                       |rounded = { round( val = lv_average dec = 0 mode = cl_abap_math=>round_half_up ) }| ).
    ENDTRY.
  ENDMETHOD.


  METHOD show_revenue.
    write_title( TEXT-002 ).
    DATA(lt_revenues) = mo_queries->get_revenue( iv_currency = 'EUR' ).
    write_table( lt_revenues ).
    IF line_exists( lt_revenues[ revenue_visible = abap_false ] ).
      mo_out->write( `Hidden amounts: no authorization Z_12_CARR with ACTVT 03 for those airlines.` ).
    ENDIF.
  ENDMETHOD.


  METHOD show_flights.
    write_title( TEXT-003 ).
    TRY.
        DATA(lt_carriers) = VALUE zcl_12_03_flight_queries=>tt_carrier_range(
                              sign = 'I' option = 'EQ' ( low = 'IB' ) ( low = 'AV' ) ( low = 'LA' ) ).
        mo_out->write( `Page 1 and page 2 (OFFSET 5) of IB, AV and LA by occupancy:` ).
        DATA(lt_page_1) = mo_queries->get_flights( it_carriers = lt_carriers iv_max_rows = 5 ).
        write_table( lt_page_1 ).
        write_table( mo_queries->get_flights( it_carriers = lt_carriers iv_max_rows = 5 iv_offset = 5 ) ).

        " The same rule in ABAP as an enumeration (CONV: packed number -> decfloat34)
        DATA(lv_band) = zcl_12_04_booking_stats=>classify_occupancy(
                          CONV #( lt_page_1[ 1 ]-occupancy_percent ) ).
        mo_out->write( |First flight as ENUM: { CONV string( lv_band ) }| ).

        mo_out->write( `Flights from or to a city starting with "Bog", next departure first:` ).
        write_table( mo_queries->get_flights( iv_city_pattern = `Bog*` iv_sort_by = `days_to_departure`
                                              iv_descending   = abap_false iv_max_rows = 3 ) ).

        " A sort field outside the whitelist is rejected (no SQL injection)
        mo_queries->get_flights( iv_sort_by = `PRICE; DELETE FROM ztb_12_01_book` ).
      CATCH zcx_12_02_flight_error INTO DATA(lx_error).
        mo_out->write( |Rejected: { lx_error->get_text( ) }| ).
    ENDTRY.
  ENDMETHOD.


  METHOD show_departures_utc.
    write_title( TEXT-004 ).
    LOOP AT mo_queries->get_next_departures( ) INTO DATA(ls_departure).
      DATA(lv_utc) = zcl_12_04_booking_stats=>to_utc( iv_date      = ls_departure-flight_date
                                                      iv_time      = ls_departure-departure_time
                                                      iv_time_zone = ls_departure-time_zone ).
      mo_out->write( |{ ls_departure-carrier_id } { ls_departure-connection_id } from { ls_departure-airport_from }: | &&
                     |{ ls_departure-flight_date DATE = ISO } { ls_departure-departure_time TIME = ISO } | &&
                     |{ ls_departure-time_zone } = { lv_utc TIMESTAMP = ISO } UTC| ).
    ENDLOOP.
  ENDMETHOD.


  METHOD show_routes.
    write_title( TEXT-005 ).
    write_table( mo_queries->get_top_routes( ) ).
  ENDMETHOD.


  METHOD show_airports.
    write_title( TEXT-006 ).
    write_table( mo_queries->get_airport_sets( ) ).
  ENDMETHOD.


  METHOD show_customers.
    write_title( TEXT-007 ).
    write_table( mo_queries->get_customers_no_bookings( ) ).
    mo_out->write( |Customers with at least one cancellation (EXISTS): { mo_queries->count_customers_cancelled( ) }| ).
    mo_out->write( `Flights fuller than ALL flights of AA:` ).
    write_table( mo_queries->get_flights_fuller_than_all( 'AA' ) ).

    SELECT FROM ztb_12_01_cust FIELDS * ORDER BY customer_id INTO TABLE @DATA(lt_customers).
    mo_out->write( `Customers with an invalid e-mail (PCRE, SPLIT, FIND, SHIFT, OVERLAY, REPLACE):` ).
    write_table( zcl_12_04_booking_stats=>check_customers( lt_customers ) ).
  ENDMETHOD.


  METHOD show_dynamic_sql.
    write_title( TEXT-008 ).
    TRY.
        DATA(lr_carriers) = mo_queries->select_dynamic( iv_table       = `ztb_12_01_carr`
                                                        iv_columns     = `carrier_id, name, currency_code`
                                                        iv_filter_name = `currency_code`
                                                        iv_filter_val  = `USD` ).
        ASSIGN lr_carriers->* TO FIELD-SYMBOL(<lt_carriers>).
        mo_out->write( |SELECT carrier_id, name, currency_code FROM ZTB_12_01_CARR WHERE currency_code = 'USD': | &&
                       |{ lines( <lt_carriers> ) } rows| ).
      CATCH zcx_12_02_flight_error INTO DATA(lx_error).
        mo_out->write( lx_error->get_text( ) ).
    ENDTRY.

    " Injection attempt in the value: quote( ) turns it into one literal, never into SQL
    TRY.
        mo_queries->select_dynamic( iv_table       = `ztb_12_01_carr`
                                    iv_columns     = `carrier_id`
                                    iv_filter_name = `currency_code`
                                    iv_filter_val  = `USD' OR '1' = '1` ).
        mo_out->write( `Injection attempt returned no extra rows` ).
      CATCH zcx_12_02_flight_error INTO lx_error.
        mo_out->write( |Value "USD' OR '1' = '1" treated as a literal -> { lx_error->get_text( ) }| ).
    ENDTRY.

    " A table outside the whitelist is rejected before any SQL is executed
    TRY.
        mo_queries->select_dynamic( iv_table = `ztb_12_01_book` iv_columns = `amount` ).
      CATCH zcx_12_02_flight_error INTO lx_error.
        mo_out->write( |Table ZTB_12_01_BOOK: { lx_error->get_text( ) }| ).
    ENDTRY.
  ENDMETHOD.


  METHOD show_internal_tables.
    write_title( TEXT-009 ).
    write_table( it_table = mo_stats->get_booking_mix( ) iv_max_rows = 6 ).
    mo_out->write( `Active future bookings per travel class (COLLECT):` ).
    write_table( mo_stats->get_class_totals( ) ).

    TRY.
        SELECT FROM ztb_12_01_carr FIELDS * INTO TABLE @DATA(lt_carriers).
        DATA(lt_reports) = zcl_12_04_booking_stats=>build_carrier_report(
                             it_flights  = mo_queries->get_flights( iv_sort_by = `CARRIER_ID` iv_descending = abap_false
                                                                    iv_max_rows = 1000 )
                             it_carriers = lt_carriers ).
        mo_out->write( `Deep structure ZST_12_01_CARRIER_REPORT (airline + table of its flights):` ).
        write_table( lt_reports ).
      CATCH zcx_12_02_flight_error INTO DATA(lx_error).
        mo_out->write( lx_error->get_text( ) ).
    ENDTRY.
  ENDMETHOD.


  METHOD show_write_operations.
    write_title( TEXT-010 ).
    DATA(lv_today) = cl_abap_context_info=>get_system_date( ).

    " The next future flight with a free seat (deterministic: ORDER BY + UP TO 1 ROWS)
    SELECT FROM ztb_12_01_flight
      FIELDS carrier_id, connection_id, flight_date, price, currency_code
      WHERE flight_date    > @lv_today
        AND seats_occupied < ztb_12_01_flight~seats_max
      ORDER BY flight_date, carrier_id, connection_id
      INTO TABLE @DATA(lt_free_flights)
      UP TO 1 ROWS.
    IF lt_free_flights IS INITIAL.
      mo_out->write( `No flight with free seats found.` ).
      RETURN.
    ENDIF.
    DATA(ls_flight) = lt_free_flights[ 1 ].

    DATA(ls_booking) = VALUE ztb_12_01_book( carrier_id    = ls_flight-carrier_id
                                             connection_id = ls_flight-connection_id
                                             flight_date   = ls_flight-flight_date
                                             booking_id    = mo_service->next_booking_id( )
                                             customer_id   = '000001'
                                             travel_class  = 'Y'
                                             booking_date  = lv_today
                                             amount        = ls_flight-price
                                             currency_code = ls_flight-currency_code
                                             status        = 'N' ).
    TRY.
        mo_service->create_booking( ls_booking ).
        mo_service->cancel_booking( iv_carrier_id    = ls_booking-carrier_id
                                    iv_connection_id = ls_booking-connection_id
                                    iv_flight_date   = ls_booking-flight_date
                                    iv_booking_id    = ls_booking-booking_id ).
        mo_service->save( ).
        mo_out->write( |Booking { ls_booking-booking_id } created and cancelled, COMMIT WORK done. Change log:| ).
        SELECT FROM ztb_12_01_log
          FIELDS changed_at, changed_by, carrier_id, booking_id, action
          WHERE booking_id = @ls_booking-booking_id
          ORDER BY changed_at
          INTO TABLE @DATA(lt_log).
        write_table( lt_log ).
      CATCH zcx_12_02_flight_error INTO DATA(lx_error).
        mo_service->undo( ).
        mo_out->write( |ROLLBACK WORK: { lx_error->get_text( ) }| ).
    ENDTRY.

    " Mass INSERT with and without exception handling: three keys that already exist
    SELECT FROM ztb_12_01_book FIELDS * ORDER BY PRIMARY KEY "#EC CI_NOWHERE
      INTO TABLE @DATA(lt_existing) UP TO 3 ROWS.
    mo_service->import_bookings( EXPORTING it_bookings   = lt_existing
                                 IMPORTING ev_inserted   = DATA(lv_inserted)
                                           ev_duplicates = DATA(lv_duplicates) ).
    mo_out->write( |INSERT ... ACCEPTING DUPLICATE KEYS: { lv_inserted } inserted, { lv_duplicates } duplicates skipped| ).
    TRY.
        mo_service->import_bookings_strict( lt_existing ).
      CATCH zcx_12_02_flight_error INTO lx_error.
        mo_service->undo( ).
        mo_out->write( |INSERT FROM TABLE without ACCEPTING: { lx_error->get_text( ) }| ).
    ENDTRY.
  ENDMETHOD.


  METHOD write_title.
    mo_out->write( ` ` ).
    mo_out->write( iv_title ).
    mo_out->write( repeat( val = `=` occ = strlen( iv_title ) ) ).
  ENDMETHOD.


  METHOD write_table.
    LOOP AT zcl_12_04_table_printer=>to_text( it_table    = it_table
                                              iv_max_rows = iv_max_rows ) INTO DATA(lv_line).
      mo_out->write( lv_line ).
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.
