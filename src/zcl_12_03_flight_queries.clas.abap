"! <p class="shorttext synchronized">Final project: ABAP SQL queries (classes 10-11)</p>
"! All reports of the final project written in ABAP SQL with push down:
"! joins, aggregations, subqueries, set operations, WITH, global temporary
"! table, dynamic SQL and SQL functions (currency and unit conversion).
CLASS zcl_12_03_flight_queries DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    TYPES:
      tt_carrier_range TYPE RANGE OF zde_12_01_carrier_id,

      BEGIN OF ty_carrier_kpi,
        carrier_id    TYPE zde_12_01_carrier_id,
        carrier_name  TYPE ztb_12_01_carr-name,
        flights       TYPE i,
        avg_occupancy TYPE p LENGTH 9 DECIMALS 2,
        full_flights  TYPE i,
        bookings      TYPE i,
        cancelled     TYPE i,
      END OF ty_carrier_kpi,
      tt_carrier_kpis TYPE STANDARD TABLE OF ty_carrier_kpi WITH EMPTY KEY,

      BEGIN OF ty_revenue,
        carrier_id      TYPE zde_12_01_carrier_id,
        revenue         TYPE p LENGTH 16 DECIMALS 2,
        currency_code   TYPE ztb_12_01_carr-currency_code,
        revenue_visible TYPE abap_bool,
      END OF ty_revenue,
      tt_revenues TYPE STANDARD TABLE OF ty_revenue WITH EMPTY KEY,

      BEGIN OF ty_route,
        carrier_id        TYPE zde_12_01_carrier_id,
        connection_id     TYPE ztb_12_01_conn-connection_id,
        city_from         TYPE ztb_12_01_airp-city,
        city_to           TYPE ztb_12_01_airp-city,
        distance_miles    TYPE p LENGTH 9 DECIMALS 0,
        flights           TYPE i,
        occupancy_percent TYPE p LENGTH 9 DECIMALS 2,
      END OF ty_route,
      tt_routes TYPE STANDARD TABLE OF ty_route WITH EMPTY KEY,

      BEGIN OF ty_airport_set,
        set_name   TYPE c LENGTH 17,
        airport_id TYPE zde_12_01_airport_id,
      END OF ty_airport_set,
      tt_airport_sets TYPE STANDARD TABLE OF ty_airport_set WITH EMPTY KEY,

      BEGIN OF ty_customer,
        customer_id TYPE ztb_12_01_cust-customer_id,
        full_name   TYPE c LENGTH 81,
        city        TYPE ztb_12_01_cust-city,
      END OF ty_customer,
      tt_customers TYPE STANDARD TABLE OF ty_customer WITH EMPTY KEY,

      BEGIN OF ty_flight_load,
        carrier_id     TYPE zde_12_01_carrier_id,
        connection_id  TYPE ztb_12_01_flight-connection_id,
        flight_date    TYPE ztb_12_01_flight-flight_date,
        seats_occupied TYPE i,
      END OF ty_flight_load,
      tt_flight_loads TYPE STANDARD TABLE OF ty_flight_load WITH EMPTY KEY,

      BEGIN OF ty_departure,
        carrier_id     TYPE zde_12_01_carrier_id,
        connection_id  TYPE ztb_12_01_flight-connection_id,
        flight_date    TYPE ztb_12_01_flight-flight_date,
        departure_time TYPE ztb_12_01_conn-departure_time,
        airport_from   TYPE zde_12_01_airport_id,
        time_zone      TYPE ztb_12_01_airp-time_zone,
      END OF ty_departure,
      tt_departures TYPE STANDARD TABLE OF ty_departure WITH EMPTY KEY.

    CONSTANTS c_allowed_sort_fields TYPE string
      VALUE `CARRIER_ID,FLIGHT_DATE,OCCUPANCY_PERCENT,DAYS_TO_DEPARTURE`.

    METHODS constructor
      IMPORTING io_authority TYPE REF TO zif_12_05_authority OPTIONAL.

    "! KPIs per airline: WITH (two common table expressions) + joins + aggregates
    METHODS get_carrier_kpis
      RETURNING VALUE(rt_kpis) TYPE tt_carrier_kpis.

    "! Confirmed revenue converted to one currency (currency_conversion), ACTVT 03 per airline
    METHODS get_revenue
      IMPORTING iv_currency        TYPE ztb_12_01_carr-currency_code
                iv_rate_date       TYPE d OPTIONAL
      RETURNING VALUE(rt_revenues) TYPE tt_revenues.

    "! Upcoming flights: ranges, LIKE with ESCAPE, CASE, date function, dynamic ORDER BY, OFFSET
    METHODS get_flights
      IMPORTING iv_key_date       TYPE d OPTIONAL
                it_carriers       TYPE tt_carrier_range OPTIONAL
                iv_city_pattern   TYPE string DEFAULT `*`
                iv_sort_by        TYPE string DEFAULT `OCCUPANCY_PERCENT`
                iv_descending     TYPE abap_bool DEFAULT abap_true
                iv_offset         TYPE i DEFAULT 0
                iv_max_rows       TYPE i DEFAULT 10
      RETURNING VALUE(rt_flights) TYPE ztt_12_01_flight_info
      RAISING   zcx_12_02_flight_error.

    "! Next departures with local time and time zone of the departure airport
    METHODS get_next_departures
      IMPORTING iv_rows              TYPE i DEFAULT 3
      RETURNING VALUE(rt_departures) TYPE tt_departures.

    "! Top routes: aggregation into a global temporary table, then join + unit_conversion
    METHODS get_top_routes
      IMPORTING iv_top           TYPE i DEFAULT 5
      RETURNING VALUE(rt_routes) TYPE tt_routes.

    "! Airports by traffic: UNION, INTERSECT and EXCEPT
    METHODS get_airport_sets
      RETURNING VALUE(rt_sets) TYPE tt_airport_sets.

    "! Customers without bookings: LEFT OUTER JOIN + IS NULL + SQL string functions
    METHODS get_customers_no_bookings
      RETURNING VALUE(rt_customers) TYPE tt_customers.

    "! Customers with at least one cancellation: subquery with EXISTS
    METHODS count_customers_cancelled
      RETURNING VALUE(rv_count) TYPE i.

    "! Flights fuller than every flight of an airline: subquery with ALL
    METHODS get_flights_fuller_than_all
      IMPORTING iv_carrier_id   TYPE zde_12_01_carrier_id
      RETURNING VALUE(rt_loads) TYPE tt_flight_loads.

    "! Dynamic SQL: table, columns and filter built at runtime (whitelists + quote)
    METHODS select_dynamic
      IMPORTING iv_table       TYPE string
                iv_columns     TYPE string
                iv_filter_name TYPE string OPTIONAL
                iv_filter_val  TYPE string OPTIONAL
      RETURNING VALUE(rr_data) TYPE REF TO data
      RAISING   zcx_12_02_flight_error.

  PRIVATE SECTION.
    DATA mo_authority TYPE REF TO zif_12_05_authority.

    METHODS build_order_by
      IMPORTING iv_sort_by         TYPE string
                iv_descending      TYPE abap_bool
      RETURNING VALUE(rv_order_by) TYPE string
      RAISING   zcx_12_02_flight_error.

    METHODS to_like_pattern
      IMPORTING iv_pattern        TYPE string
      RETURNING VALUE(rv_pattern) TYPE string.
ENDCLASS.



CLASS zcl_12_03_flight_queries IMPLEMENTATION.

  METHOD constructor.
    mo_authority = COND #( WHEN io_authority IS BOUND THEN io_authority
                           ELSE NEW zcl_12_05_authority( ) ).
  ENDMETHOD.


  METHOD get_carrier_kpis.
    WITH
      +flights AS ( SELECT FROM ztb_12_01_flight
                      FIELDS carrier_id,
                             COUNT(*) AS flights,
                             AVG( division( seats_occupied * 100, seats_max, 2 ) AS DEC( 9, 2 ) ) AS avg_occupancy,
                             SUM( CASE WHEN seats_occupied * 100 >= seats_max * 95 THEN 1 ELSE 0 END ) AS full_flights
                      GROUP BY carrier_id ),
      +bookings AS ( SELECT FROM ztb_12_01_book
                       FIELDS carrier_id,
                              COUNT(*) AS bookings,
                              SUM( CASE status WHEN 'X' THEN 1 ELSE 0 END ) AS cancelled
                       GROUP BY carrier_id )
      SELECT FROM ztb_12_01_carr AS carrier
        INNER JOIN +flights  AS flights  ON flights~carrier_id  = carrier~carrier_id
        INNER JOIN +bookings AS bookings ON bookings~carrier_id = carrier~carrier_id
        FIELDS carrier~carrier_id,
               carrier~name AS carrier_name,
               flights~flights,
               flights~avg_occupancy,
               flights~full_flights,
               bookings~bookings,
               bookings~cancelled
        ORDER BY carrier~carrier_id
        INTO CORRESPONDING FIELDS OF TABLE @rt_kpis.
  ENDMETHOD.


  METHOD get_revenue.
    DATA(lv_rate_date) = COND d( WHEN iv_rate_date IS INITIAL
                                 THEN cl_abap_context_info=>get_system_date( )
                                 ELSE iv_rate_date ).

    " Conversion row by row in the common table expression, sum outside
    WITH
      +converted AS ( SELECT FROM ztb_12_01_book
                        FIELDS carrier_id,
                               currency_conversion( amount             = amount,
                                                    source_currency    = currency_code,
                                                    target_currency    = @iv_currency,
                                                    exchange_rate_date = @lv_rate_date,
                                                    on_error           = @sql_currency_conversion=>c_on_error-set_to_null )
                                 AS amount_converted
                        WHERE status = 'C' )
      SELECT FROM +converted
        FIELDS carrier_id,
               SUM( amount_converted ) AS revenue
        GROUP BY carrier_id
        HAVING SUM( amount_converted ) > 0
        ORDER BY revenue DESCENDING
        INTO CORRESPONDING FIELDS OF TABLE @rt_revenues.

    LOOP AT rt_revenues ASSIGNING FIELD-SYMBOL(<ls_revenue>).
      <ls_revenue>-currency_code   = iv_currency.
      <ls_revenue>-revenue_visible = mo_authority->can_display_revenue( <ls_revenue>-carrier_id ).
      IF <ls_revenue>-revenue_visible = abap_false.
        CLEAR <ls_revenue>-revenue.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.


  METHOD get_flights.
    DATA(lv_key_date) = COND d( WHEN iv_key_date IS INITIAL
                                THEN cl_abap_context_info=>get_system_date( )
                                ELSE iv_key_date ).
    DATA(lv_order_by) = build_order_by( iv_sort_by = iv_sort_by iv_descending = iv_descending ).
    DATA(lv_pattern)  = to_like_pattern( iv_city_pattern ).

    SELECT FROM ztb_12_01_flight AS flight
      INNER JOIN ztb_12_01_conn AS conn     ON  conn~carrier_id    = flight~carrier_id
                                            AND conn~connection_id = flight~connection_id
      INNER JOIN ztb_12_01_airp AS air_from ON  air_from~airport_id = conn~airport_from
      INNER JOIN ztb_12_01_airp AS air_to   ON  air_to~airport_id   = conn~airport_to
      FIELDS flight~carrier_id                                         AS carrier_id,
             flight~connection_id                                      AS connection_id,
             flight~flight_date                                        AS flight_date,
             air_from~city                                             AS city_from,
             air_to~city                                               AS city_to,
             division( flight~seats_occupied * 100, flight~seats_max, 2 ) AS occupancy_percent,
             CASE WHEN flight~seats_occupied * 100 >= flight~seats_max * 95 THEN 'FULL'
                  WHEN flight~seats_occupied * 100 >= flight~seats_max * 70 THEN 'HIGH'
                  ELSE 'OK'
             END                                                       AS occupancy_band,
             dats_days_between( @lv_key_date, flight~flight_date )     AS days_to_departure
      WHERE flight~flight_date >= @lv_key_date
        AND flight~carrier_id IN @it_carriers
        AND ( air_from~city LIKE @lv_pattern ESCAPE '#'
           OR air_to~city   LIKE @lv_pattern ESCAPE '#' )
      ORDER BY (lv_order_by)
      INTO CORRESPONDING FIELDS OF TABLE @rt_flights
      UP TO @iv_max_rows ROWS
      OFFSET @iv_offset.
  ENDMETHOD.


  METHOD get_next_departures.
    DATA(lv_today) = cl_abap_context_info=>get_system_date( ).

    SELECT FROM ztb_12_01_flight AS flight
      INNER JOIN ztb_12_01_conn AS conn    ON  conn~carrier_id    = flight~carrier_id
                                           AND conn~connection_id = flight~connection_id
      INNER JOIN ztb_12_01_airp AS airport ON  airport~airport_id = conn~airport_from
      FIELDS flight~carrier_id, flight~connection_id, flight~flight_date,
             conn~departure_time, conn~airport_from, airport~time_zone
      WHERE flight~flight_date > @lv_today
      ORDER BY flight~flight_date, conn~departure_time, flight~carrier_id
      INTO TABLE @rt_departures
      UP TO @iv_rows ROWS.
  ENDMETHOD.


  METHOD get_top_routes.
    DATA lv_mile TYPE ztb_12_01_conn-distance_unit VALUE 'MI'.

    " 1. Aggregate into the global temporary table (lives only until the next commit)
    DELETE FROM ztb_12_01_gtt.                          "#EC CI_NOWHERE
    INSERT ztb_12_01_gtt FROM ( SELECT FROM ztb_12_01_flight
                                  FIELDS carrier_id,
                                         connection_id,
                                         CAST( COUNT(*) AS INT4 ) AS flights,
                                         SUM( seats_max )         AS seats_max,
                                         SUM( seats_occupied )    AS seats_occupied
                                  GROUP BY carrier_id, connection_id ).

    " 2. Join the intermediate result with the master data
    SELECT FROM ztb_12_01_gtt AS stats
      INNER JOIN ztb_12_01_conn AS conn     ON  conn~carrier_id    = stats~carrier_id
                                            AND conn~connection_id = stats~connection_id
      INNER JOIN ztb_12_01_airp AS air_from ON  air_from~airport_id = conn~airport_from
      INNER JOIN ztb_12_01_airp AS air_to   ON  air_to~airport_id   = conn~airport_to
      FIELDS stats~carrier_id,
             stats~connection_id,
             air_from~city AS city_from,
             air_to~city   AS city_to,
             unit_conversion( quantity    = conn~distance,
                              source_unit = conn~distance_unit,
                              target_unit = @lv_mile,
                              on_error    = @sql_unit_conversion=>c_on_error-set_to_null ) AS distance_miles,
             stats~flights,
             division( stats~seats_occupied * 100, stats~seats_max, 2 ) AS occupancy_percent
      WHERE stats~seats_max > 0
      ORDER BY occupancy_percent DESCENDING, stats~carrier_id, stats~connection_id
      INTO CORRESPONDING FIELDS OF TABLE @rt_routes
      UP TO @iv_top ROWS.

    " 3. A global temporary table must be emptied before the end of the LUW
    DELETE FROM ztb_12_01_gtt.                          "#EC CI_NOWHERE
  ENDMETHOD.


  METHOD get_airport_sets.
    " Set operations over the complete (small) master data: no WHERE on purpose
    SELECT FROM ztb_12_01_conn FIELDS 'DEPART OR ARRIVE' AS set_name, airport_from AS airport_id "#EC CI_NOWHERE
    UNION
    SELECT FROM ztb_12_01_conn FIELDS 'DEPART OR ARRIVE' AS set_name, airport_to AS airport_id
    INTO TABLE @rt_sets.

    SELECT FROM ztb_12_01_conn FIELDS 'DEPART AND ARRIVE' AS set_name, airport_from AS airport_id "#EC CI_NOWHERE
    INTERSECT
    SELECT FROM ztb_12_01_conn FIELDS 'DEPART AND ARRIVE' AS set_name, airport_to AS airport_id
    APPENDING TABLE @rt_sets.

    SELECT FROM ztb_12_01_airp FIELDS 'NO DEPARTURES' AS set_name, airport_id "#EC CI_NOWHERE
    EXCEPT
    SELECT FROM ztb_12_01_conn FIELDS 'NO DEPARTURES' AS set_name, airport_from AS airport_id
    APPENDING TABLE @rt_sets.

    SORT rt_sets BY set_name airport_id.
  ENDMETHOD.


  METHOD get_customers_no_bookings.
    " Customers without a matching booking get NULL in the booking columns
    SELECT FROM ztb_12_01_cust AS customer
      LEFT OUTER JOIN ztb_12_01_book AS booking ON booking~customer_id = customer~customer_id
      FIELDS customer~customer_id,
             concat_with_space( customer~first_name, upper( customer~last_name ), 1 ) AS full_name,
             customer~city
      WHERE booking~booking_id IS NULL
      ORDER BY customer~customer_id
      INTO CORRESPONDING FIELDS OF TABLE @rt_customers.
  ENDMETHOD.


  METHOD count_customers_cancelled.
    SELECT COUNT(*) FROM ztb_12_01_cust AS customer
      WHERE EXISTS ( SELECT booking_id FROM ztb_12_01_book
                       WHERE customer_id = customer~customer_id
                         AND status      = 'X' )
      INTO @rv_count.
  ENDMETHOD.


  METHOD get_flights_fuller_than_all.
    SELECT FROM ztb_12_01_flight
      FIELDS carrier_id, connection_id, flight_date, seats_occupied
      WHERE carrier_id    <> @iv_carrier_id
        AND seats_occupied > ALL ( SELECT seats_occupied FROM ztb_12_01_flight
                                     WHERE carrier_id = @iv_carrier_id )
      ORDER BY seats_occupied DESCENDING, carrier_id, connection_id, flight_date
      INTO TABLE @rt_loads
      UP TO 5 ROWS.
  ENDMETHOD.


  METHOD select_dynamic.
    FIELD-SYMBOLS <lt_data> TYPE STANDARD TABLE.

    TRY.
        " Only project tables, only syntactically valid column names, values quoted
        DATA(lv_table) = cl_abap_dyn_prg=>check_whitelist_tab(
                           val       = to_upper( iv_table )
                           whitelist = VALUE string_hashed_table( ( `ZTB_12_01_CARR` ) ( `ZTB_12_01_AIRP` )
                                                                  ( `ZTB_12_01_CONN` ) ( `ZTB_12_01_CUST` ) ) ).
        SPLIT iv_columns AT ',' INTO TABLE DATA(lt_columns).
        DATA(lv_columns) = concat_lines_of(
                             table = VALUE string_table( FOR lv_col IN lt_columns
                                                         ( cl_abap_dyn_prg=>check_column_name( condense( lv_col ) ) ) )
                             sep   = `, ` ).
        DATA(lv_where) = COND string(
                           WHEN iv_filter_name IS INITIAL THEN ``
                           ELSE |{ cl_abap_dyn_prg=>check_column_name( iv_filter_name ) } = | &&
                                |{ cl_abap_dyn_prg=>quote( iv_filter_val ) }| ).
      CATCH cx_abap_not_in_whitelist cx_abap_invalid_name INTO DATA(lx_invalid).
        RAISE EXCEPTION NEW zcx_12_02_flight_error(
          iv_text = |Dynamic SQL rejected: { lx_invalid->get_text( ) }| previous = lx_invalid ).
    ENDTRY.

    " Anonymous data object of the type of the chosen table
    CREATE DATA rr_data TYPE STANDARD TABLE OF (lv_table).
    ASSIGN rr_data->* TO <lt_data>.

    " Errors of dynamic SQL only appear at runtime: catch them
    TRY.
        SELECT (lv_columns)
          FROM (lv_table)
          WHERE (lv_where)
          INTO CORRESPONDING FIELDS OF TABLE @<lt_data>.
      CATCH cx_sy_dynamic_osql_error cx_sy_open_sql_data_error INTO DATA(lx_sql).
        RAISE EXCEPTION NEW zcx_12_02_flight_error(
          iv_text = |Dynamic SQL failed: { lx_sql->get_text( ) }| previous = lx_sql ).
    ENDTRY.
  ENDMETHOD.


  METHOD build_order_by.
    DATA(lv_field) = to_upper( condense( iv_sort_by ) ).
    " Dynamic ORDER BY only with values from a closed list (no SQL injection)
    TRY.
        cl_abap_dyn_prg=>check_whitelist_str( val = lv_field whitelist = c_allowed_sort_fields ).
      CATCH cx_abap_not_in_whitelist INTO DATA(lx_not_allowed).
        RAISE EXCEPTION NEW zcx_12_02_flight_error(
          iv_text  = |Sort field '{ iv_sort_by }' is not allowed. Allowed: { c_allowed_sort_fields }|
          previous = lx_not_allowed ).
    ENDTRY.

    DATA(lt_parts) = VALUE string_table(
      ( |{ lv_field } { COND #( WHEN iv_descending = abap_true THEN `DESCENDING` ELSE `ASCENDING` ) }| ) ).
    LOOP AT VALUE string_table( ( `CARRIER_ID` ) ( `CONNECTION_ID` ) ( `FLIGHT_DATE` ) ) INTO DATA(lv_tie_breaker)
         WHERE table_line <> lv_field.
      APPEND lv_tie_breaker TO lt_parts.
    ENDLOOP.
    rv_order_by = concat_lines_of( table = lt_parts sep = `, ` ).
  ENDMETHOD.


  METHOD to_like_pattern.
    " User wildcards * and + become SQL % and _; real % and _ are escaped with #
    rv_pattern = iv_pattern.
    REPLACE ALL OCCURRENCES OF `#` IN rv_pattern WITH `##`.
    REPLACE ALL OCCURRENCES OF `%` IN rv_pattern WITH `#%`.
    REPLACE ALL OCCURRENCES OF `_` IN rv_pattern WITH `#_`.
    REPLACE ALL OCCURRENCES OF `*` IN rv_pattern WITH `%`.
    REPLACE ALL OCCURRENCES OF `+` IN rv_pattern WITH `_`.
  ENDMETHOD.

ENDCLASS.
