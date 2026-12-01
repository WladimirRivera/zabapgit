"! <p class="shorttext synchronized">Final project: demo data generator (F9)</p>
"! Deletes and regenerates the flight model of the final project.
"! Data is deterministic (fixed random seed) and relative to the system date,
"! so every run produces past and future flights.
CLASS zcl_12_02_data_generator DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.

    TYPES:
      tt_carriers    TYPE STANDARD TABLE OF ztb_12_01_carr WITH EMPTY KEY,
      tt_airports    TYPE STANDARD TABLE OF ztb_12_01_airp WITH EMPTY KEY,
      tt_connections TYPE STANDARD TABLE OF ztb_12_01_conn WITH EMPTY KEY,
      tt_flights     TYPE STANDARD TABLE OF ztb_12_01_flight WITH EMPTY KEY,
      tt_customers   TYPE STANDARD TABLE OF ztb_12_01_cust WITH EMPTY KEY,
      tt_bookings    TYPE STANDARD TABLE OF ztb_12_01_book WITH EMPTY KEY,
      BEGIN OF ty_counts,
        carriers    TYPE i,
        airports    TYPE i,
        connections TYPE i,
        flights     TYPE i,
        customers   TYPE i,
        bookings    TYPE i,
      END OF ty_counts.

    "! Deletes all project data and inserts a new data set
    METHODS generate
      RETURNING VALUE(rs_counts) TYPE ty_counts.

  PRIVATE SECTION.
    CONSTANTS:
      c_seed                TYPE i VALUE 20261202,
      c_weeks_back          TYPE i VALUE 9,
      c_weeks_ahead         TYPE i VALUE 17,
      "! The last customers never book (LEFT OUTER JOIN / IS NULL examples)
      c_customers_no_flight TYPE i VALUE 5.

    DATA mo_random TYPE REF TO cl_abap_random_int.
    DATA mv_today  TYPE d.

    METHODS build_carriers
      RETURNING VALUE(rt_carriers) TYPE tt_carriers.

    METHODS build_airports
      RETURNING VALUE(rt_airports) TYPE tt_airports.

    METHODS build_connections
      RETURNING VALUE(rt_connections) TYPE tt_connections.

    METHODS build_customers
      RETURNING VALUE(rt_customers) TYPE tt_customers.

    METHODS build_flights
      IMPORTING it_connections    TYPE tt_connections
                it_carriers       TYPE tt_carriers
      RETURNING VALUE(rt_flights) TYPE tt_flights.

    METHODS build_bookings
      IMPORTING it_customers       TYPE tt_customers
      CHANGING  ct_flights         TYPE tt_flights
      RETURNING VALUE(rt_bookings) TYPE tt_bookings.
ENDCLASS.



CLASS zcl_12_02_data_generator IMPLEMENTATION.

  METHOD if_oo_adt_classrun~main.
    DATA(ls_counts) = generate( ).
    out->write( |Final project data generated on { mv_today DATE = ISO }:| ).
    out->write( |  Airlines:    { ls_counts-carriers }| ).
    out->write( |  Airports:    { ls_counts-airports }| ).
    out->write( |  Connections: { ls_counts-connections }| ).
    out->write( |  Flights:     { ls_counts-flights }| ).
    out->write( |  Customers:   { ls_counts-customers }| ).
    out->write( |  Bookings:    { ls_counts-bookings }| ).
  ENDMETHOD.


  METHOD generate.
    mv_today  = cl_abap_context_info=>get_system_date( ).
    mo_random = cl_abap_random_int=>create( seed = c_seed min = 0 max = 99 ).

    DATA(lt_carriers)    = build_carriers( ).
    DATA(lt_airports)    = build_airports( ).
    DATA(lt_connections) = build_connections( ).
    DATA(lt_customers)   = build_customers( ).
    DATA(lt_flights)     = build_flights( it_connections = lt_connections
                                          it_carriers    = lt_carriers ).
    DATA(lt_bookings)    = build_bookings( EXPORTING it_customers = lt_customers
                                           CHANGING  ct_flights   = lt_flights ).

    " Children first, parents last. No WHERE on purpose: the generator
    " replaces the complete demo data set of the project tables.
    DELETE FROM ztb_12_01_log.                          "#EC CI_NOWHERE
    DELETE FROM ztb_12_01_book.                         "#EC CI_NOWHERE
    DELETE FROM ztb_12_01_flight.                       "#EC CI_NOWHERE
    DELETE FROM ztb_12_01_conn.                         "#EC CI_NOWHERE
    DELETE FROM ztb_12_01_cust.                         "#EC CI_NOWHERE
    DELETE FROM ztb_12_01_airp.                         "#EC CI_NOWHERE
    DELETE FROM ztb_12_01_carr.                         "#EC CI_NOWHERE

    INSERT ztb_12_01_carr   FROM TABLE @lt_carriers.
    INSERT ztb_12_01_airp   FROM TABLE @lt_airports.
    INSERT ztb_12_01_conn   FROM TABLE @lt_connections.
    INSERT ztb_12_01_cust   FROM TABLE @lt_customers.
    INSERT ztb_12_01_flight FROM TABLE @lt_flights.
    INSERT ztb_12_01_book   FROM TABLE @lt_bookings.
    COMMIT WORK.

    rs_counts = VALUE #( carriers    = lines( lt_carriers )
                         airports    = lines( lt_airports )
                         connections = lines( lt_connections )
                         flights     = lines( lt_flights )
                         customers   = lines( lt_customers )
                         bookings    = lines( lt_bookings ) ).
  ENDMETHOD.


  METHOD build_carriers.
    rt_carriers = VALUE #(
      ( carrier_id = 'LH' name = 'Lufthansa'         currency_code = 'EUR' url = 'https://www.lufthansa.com' )
      ( carrier_id = 'IB' name = 'Iberia'            currency_code = 'EUR' url = 'https://www.iberia.com' )
      ( carrier_id = 'AA' name = 'American Airlines' currency_code = 'USD' url = 'https://www.aa.com' )
      ( carrier_id = 'LA' name = 'LATAM'             currency_code = 'USD' url = 'https://www.latamairlines.com' )
      ( carrier_id = 'AV' name = 'Avianca'           currency_code = 'USD' url = 'https://www.avianca.com' )
      ( carrier_id = 'AM' name = 'Aeromexico'        currency_code = 'USD' url = 'https://www.aeromexico.com' ) ).
  ENDMETHOD.


  METHOD build_airports.
    " CCS and LAX get no connection at all, SCL and BCN only arrivals
    rt_airports = VALUE #(
      ( airport_id = 'FRA' name = 'Frankfurt International'   city = 'Frankfurt'   country = 'DE' time_zone = 'CET' )
      ( airport_id = 'MAD' name = 'Adolfo Suarez Barajas'     city = 'Madrid'      country = 'ES' time_zone = 'CET' )
      ( airport_id = 'BCN' name = 'El Prat'                   city = 'Barcelona'   country = 'ES' time_zone = 'CET' )
      ( airport_id = 'JFK' name = 'John F. Kennedy'           city = 'New York'    country = 'US' time_zone = 'EST' )
      ( airport_id = 'MIA' name = 'Miami International'       city = 'Miami'       country = 'US' time_zone = 'EST' )
      ( airport_id = 'LAX' name = 'Los Angeles International' city = 'Los Angeles' country = 'US' time_zone = 'UTC-8' )
      ( airport_id = 'BOG' name = 'El Dorado'                 city = 'Bogota'      country = 'CO' time_zone = 'UTC-5' )
      ( airport_id = 'MEX' name = 'Benito Juarez'             city = 'Mexico City' country = 'MX' time_zone = 'UTC-6' )
      ( airport_id = 'LIM' name = 'Jorge Chavez'              city = 'Lima'        country = 'PE' time_zone = 'UTC-5' )
      ( airport_id = 'SCL' name = 'Arturo Merino Benitez'     city = 'Santiago'    country = 'CL' time_zone = 'CHILE' )
      ( airport_id = 'GRU' name = 'Guarulhos'                 city = 'Sao Paulo'   country = 'BR' time_zone = 'BRAZIL' )
      ( airport_id = 'CCS' name = 'Simon Bolivar'             city = 'Caracas'     country = 'VE' time_zone = 'UTC-4' ) ).
  ENDMETHOD.


  METHOD build_connections.
    rt_connections = VALUE #( distance_unit = 'KM'
      ( carrier_id = 'LH' connection_id = '0400' airport_from = 'FRA' airport_to = 'JFK' departure_time = '101500' distance = 6200 )
      ( carrier_id = 'LH' connection_id = '0401' airport_from = 'JFK' airport_to = 'FRA' departure_time = '173000' distance = 6200 )
      ( carrier_id = 'IB' connection_id = '6250' airport_from = 'MAD' airport_to = 'BOG' departure_time = '120500' distance = 8030 )
      ( carrier_id = 'IB' connection_id = '6251' airport_from = 'BOG' airport_to = 'MAD' departure_time = '191000' distance = 8030 )
      ( carrier_id = 'IB' connection_id = '0100' airport_from = 'MAD' airport_to = 'BCN' departure_time = '070000' distance = 480 )
      ( carrier_id = 'AA' connection_id = '0017' airport_from = 'JFK' airport_to = 'MIA' departure_time = '083000' distance = 1760 )
      ( carrier_id = 'AA' connection_id = '0064' airport_from = 'MIA' airport_to = 'BOG' departure_time = '140000' distance = 2430 )
      ( carrier_id = 'LA' connection_id = '2450' airport_from = 'LIM' airport_to = 'SCL' departure_time = '061500' distance = 2460 )
      ( carrier_id = 'LA' connection_id = '8070' airport_from = 'GRU' airport_to = 'SCL' departure_time = '223000' distance = 2600 )
      ( carrier_id = 'AV' connection_id = '0010' airport_from = 'BOG' airport_to = 'MEX' departure_time = '093000' distance = 3160 )
      ( carrier_id = 'AV' connection_id = '0020' airport_from = 'BOG' airport_to = 'LIM' departure_time = '160000' distance = 1880 )
      ( carrier_id = 'AM' connection_id = '0400' airport_from = 'MEX' airport_to = 'MAD' departure_time = '211500' distance = 9070 ) ).
  ENDMETHOD.


  METHOD build_customers.
    TYPES: BEGIN OF ty_city,
             city    TYPE ztb_12_01_cust-city,
             country TYPE ztb_12_01_cust-country,
           END OF ty_city.
    DATA lt_cities TYPE STANDARD TABLE OF ty_city WITH EMPTY KEY.
    DATA lv_id     TYPE i.

    DATA(lt_first_names) = VALUE string_table( ( `Ana` ) ( `Luis` ) ( `Marta` ) ( `Carlos` )
                                               ( `Lucia` ) ( `Jorge` ) ( `Elena` ) ( `Pablo` ) ).
    DATA(lt_last_names)  = VALUE string_table( ( `Garcia` ) ( `Rodriguez` ) ( `Lopez` )
                                               ( `Martinez` ) ( `Perez` ) ).
    lt_cities = VALUE #( ( city = 'Madrid' country = 'ES' ) ( city = 'Bogota' country = 'CO' )
                         ( city = 'Lima' country = 'PE' )   ( city = 'Mexico City' country = 'MX' )
                         ( city = 'Caracas' country = 'VE' ) ( city = 'Santiago' country = 'CL' ) ).

    LOOP AT lt_last_names INTO DATA(lv_last_name).
      LOOP AT lt_first_names INTO DATA(lv_first_name).
        lv_id += 1.
        DATA(lv_mail_user) = to_lower( |{ lv_first_name }.{ lv_last_name }| ).
        " Every 9th customer gets an invalid e-mail address (for the regex check)
        DATA(lv_email) = COND string( WHEN lv_id MOD 9 = 0 THEN |{ lv_mail_user }#mail.com|
                                      ELSE |{ lv_mail_user }@mail.com| ).
        DATA(ls_city) = lt_cities[ ( lv_id MOD lines( lt_cities ) ) + 1 ].
        APPEND VALUE #( customer_id = lv_id
                        first_name  = lv_first_name
                        last_name   = lv_last_name
                        email       = lv_email
                        city        = ls_city-city
                        country     = ls_city-country ) TO rt_customers.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.


  METHOD build_flights.
    LOOP AT it_connections INTO DATA(ls_connection).
      DATA(lv_currency) = it_carriers[ carrier_id = ls_connection-carrier_id ]-currency_code.
      DATA(lv_plane) = CONV ztb_12_01_flight-plane_type(
                         COND #( WHEN ls_connection-distance > 7000 THEN 'A350-900'
                                 WHEN ls_connection-distance > 3000 THEN 'B787-9'
                                 ELSE 'A320neo' ) ).
      DATA(lv_seats) = SWITCH i( lv_plane WHEN 'A350-900' THEN 300
                                          WHEN 'B787-9'   THEN 250
                                          ELSE 160 ).
      " One flight per week, from 9 weeks ago to 17 weeks ahead
      DO c_weeks_back + c_weeks_ahead TIMES.
        DATA(lv_flight_date) = CONV d( mv_today + ( sy-index - c_weeks_back - 1 ) * 7 ).
        APPEND VALUE #( carrier_id     = ls_connection-carrier_id
                        connection_id  = ls_connection-connection_id
                        flight_date    = lv_flight_date
                        price          = ls_connection-distance * '0.11' + 90
                        currency_code  = lv_currency
                        plane_type     = lv_plane
                        seats_max      = lv_seats
                        seats_occupied = 0 ) TO rt_flights.
      ENDDO.
    ENDLOOP.
  ENDMETHOD.


  METHOD build_bookings.
    DATA lv_booking_id TYPE n LENGTH 8.
    DATA(lv_booking_customers) = lines( it_customers ) - c_customers_no_flight.

    LOOP AT ct_flights ASSIGNING FIELD-SYMBOL(<ls_flight>).
      " Demand between 30 % and 109 % of the seats, at most 4 % overbooking
      DATA(lv_bookings) = nmin( val1 = <ls_flight>-seats_max * ( 30 + mo_random->get_next( ) * 4 / 5 ) / 100
                                val2 = <ls_flight>-seats_max * 104 / 100 ).

      DO lv_bookings TIMES.
        lv_booking_id += 1.
        DATA(lv_dice) = mo_random->get_next( ).
        DATA(lv_class) = COND zde_12_01_travel_class( WHEN lv_dice < 5  THEN 'F'
                                                      WHEN lv_dice < 20 THEN 'C'
                                                      ELSE 'Y' ).
        DATA(lv_factor) = SWITCH decfloat16( lv_class WHEN 'F' THEN 4
                                                      WHEN 'C' THEN '2.5'
                                                      ELSE 1 ).
        DATA(lv_status) = COND zde_12_01_book_status(
                            WHEN mo_random->get_next( ) < 6         THEN 'X'
                            WHEN <ls_flight>-flight_date < mv_today THEN 'C'
                            WHEN lv_dice MOD 3 = 0                  THEN 'N'
                            ELSE 'C' ).
        DATA(lv_customer) = it_customers[ ( mo_random->get_next( ) MOD lv_booking_customers ) + 1 ]-customer_id.

        APPEND VALUE #( carrier_id    = <ls_flight>-carrier_id
                        connection_id = <ls_flight>-connection_id
                        flight_date   = <ls_flight>-flight_date
                        booking_id    = lv_booking_id
                        customer_id   = lv_customer
                        travel_class  = lv_class
                        booking_date  = <ls_flight>-flight_date - 1 - mo_random->get_next( ) * 3
                        amount        = <ls_flight>-price * lv_factor
                        currency_code = <ls_flight>-currency_code
                        status        = lv_status ) TO rt_bookings.

        " A seat is occupied by every booking that is not cancelled (never above the maximum)
        IF lv_status <> 'X' AND <ls_flight>-seats_occupied < <ls_flight>-seats_max.
          <ls_flight>-seats_occupied += 1.
        ENDIF.
      ENDDO.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.
