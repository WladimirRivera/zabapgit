"! <p class="shorttext synchronized">Final project: booking write operations (class 9)</p>
"! INSERT / UPDATE / MODIFY / DELETE on the project tables.
"! The service never commits: the caller closes the logical unit of work
"! with SAVE (COMMIT WORK) or UNDO (ROLLBACK WORK).
CLASS zcl_12_02_booking_service DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    TYPES tt_bookings TYPE STANDARD TABLE OF ztb_12_01_book WITH EMPTY KEY.

    METHODS constructor
      IMPORTING io_authority TYPE REF TO zif_12_05_authority OPTIONAL.

    "! Single INSERT + UPDATE of the occupied seats + log entry
    METHODS create_booking
      IMPORTING is_booking TYPE ztb_12_01_book
      RAISING   zcx_12_02_flight_error.

    "! UPDATE of the status + UPDATE of the occupied seats + log entry
    METHODS cancel_booking
      IMPORTING iv_carrier_id    TYPE zde_12_01_carrier_id
                iv_connection_id TYPE ztb_12_01_book-connection_id
                iv_flight_date   TYPE ztb_12_01_book-flight_date
                iv_booking_id    TYPE ztb_12_01_book-booking_id
      RAISING   zcx_12_02_flight_error.

    "! MODIFY = INSERT or UPDATE depending on the key
    METHODS upsert_customer
      IMPORTING is_customer TYPE ztb_12_01_cust.

    "! Mass INSERT that skips existing keys (sy-dbcnt = inserted rows)
    METHODS import_bookings
      IMPORTING it_bookings   TYPE tt_bookings
      EXPORTING ev_inserted   TYPE i
                ev_duplicates TYPE i.

    "! Mass INSERT that fails completely if one key exists
    METHODS import_bookings_strict
      IMPORTING it_bookings TYPE tt_bookings
      RAISING   zcx_12_02_flight_error.

    "! Mass DELETE by key
    METHODS delete_bookings
      IMPORTING it_bookings       TYPE tt_bookings
      RETURNING VALUE(rv_deleted) TYPE i.

    METHODS next_booking_id
      RETURNING VALUE(rv_booking_id) TYPE ztb_12_01_book-booking_id.

    "! COMMIT WORK: all changes since the last save become permanent
    METHODS save.

    "! ROLLBACK WORK: all changes since the last save are discarded
    METHODS undo.

  PRIVATE SECTION.
    DATA mo_authority TYPE REF TO zif_12_05_authority.

    METHODS check_change_authority
      IMPORTING iv_carrier_id TYPE zde_12_01_carrier_id
      RAISING   zcx_12_02_flight_error.

    METHODS write_log
      IMPORTING is_booking TYPE ztb_12_01_book
                iv_action  TYPE string
                iv_message TYPE string
      RAISING   zcx_12_02_flight_error.
ENDCLASS.



CLASS zcl_12_02_booking_service IMPLEMENTATION.

  METHOD constructor.
    mo_authority = COND #( WHEN io_authority IS BOUND THEN io_authority
                           ELSE NEW zcl_12_05_authority( ) ).
  ENDMETHOD.


  METHOD create_booking.
    check_change_authority( is_booking-carrier_id ).

    INSERT ztb_12_01_book FROM @is_booking.
    IF sy-subrc <> 0.
      RAISE EXCEPTION NEW zcx_12_02_flight_error(
        iv_text = |Booking { is_booking-booking_id } already exists| ).
    ENDIF.

    " Column-to-column comparison: the right-hand column must be qualified
    UPDATE ztb_12_01_flight
      SET seats_occupied = seats_occupied + 1
      WHERE carrier_id     = @is_booking-carrier_id
        AND connection_id  = @is_booking-connection_id
        AND flight_date    = @is_booking-flight_date
        AND seats_occupied < ztb_12_01_flight~seats_max.
    IF sy-dbcnt = 0.
      " The booking row is already inserted: the caller must call UNDO
      RAISE EXCEPTION NEW zcx_12_02_flight_error(
        iv_text = |Flight { is_booking-carrier_id } { is_booking-connection_id } | &&
                  |{ is_booking-flight_date DATE = ISO } is full or does not exist| ).
    ENDIF.

    write_log( is_booking = is_booking iv_action = `CREATE` iv_message = |Booking created| ).
  ENDMETHOD.


  METHOD cancel_booking.
    check_change_authority( iv_carrier_id ).

    UPDATE ztb_12_01_book
      SET status = 'X'
      WHERE carrier_id    = @iv_carrier_id
        AND connection_id = @iv_connection_id
        AND flight_date   = @iv_flight_date
        AND booking_id    = @iv_booking_id
        AND status       <> 'X'.
    IF sy-dbcnt = 0.
      RAISE EXCEPTION NEW zcx_12_02_flight_error(
        iv_text = |Booking { iv_booking_id } not found or already cancelled| ).
    ENDIF.

    UPDATE ztb_12_01_flight
      SET seats_occupied = seats_occupied - 1
      WHERE carrier_id     = @iv_carrier_id
        AND connection_id  = @iv_connection_id
        AND flight_date    = @iv_flight_date
        AND seats_occupied > 0.

    write_log( is_booking = VALUE #( carrier_id    = iv_carrier_id
                                     connection_id = iv_connection_id
                                     flight_date   = iv_flight_date
                                     booking_id    = iv_booking_id )
               iv_action  = `CANCEL`
               iv_message = |Booking cancelled| ).
  ENDMETHOD.


  METHOD upsert_customer.
    MODIFY ztb_12_01_cust FROM @is_customer.
  ENDMETHOD.


  METHOD import_bookings.
    INSERT ztb_12_01_book FROM TABLE @it_bookings ACCEPTING DUPLICATE KEYS.
    ev_inserted   = sy-dbcnt.
    ev_duplicates = lines( it_bookings ) - sy-dbcnt.
  ENDMETHOD.


  METHOD import_bookings_strict.
    TRY.
        INSERT ztb_12_01_book FROM TABLE @it_bookings.
      CATCH cx_sy_open_sql_db INTO DATA(lx_sql).
        RAISE EXCEPTION NEW zcx_12_02_flight_error(
          iv_text  = |Import cancelled, nothing was inserted: { lx_sql->get_text( ) }|
          previous = lx_sql ).
    ENDTRY.
  ENDMETHOD.


  METHOD delete_bookings.
    DELETE ztb_12_01_book FROM TABLE @it_bookings.
    rv_deleted = sy-dbcnt.
  ENDMETHOD.


  METHOD next_booking_id.
    SELECT SINGLE FROM ztb_12_01_book
      FIELDS MAX( booking_id )
      INTO @DATA(lv_max_id).
    rv_booking_id = lv_max_id + 1.
  ENDMETHOD.


  METHOD save.
    COMMIT WORK.
  ENDMETHOD.


  METHOD undo.
    ROLLBACK WORK.
  ENDMETHOD.


  METHOD check_change_authority.
    IF mo_authority->can_change_bookings( iv_carrier_id ) = abap_false.
      RAISE EXCEPTION NEW zcx_12_02_flight_error(
        iv_text = |No authorization Z_12_CARR / ACTVT 02 for airline { iv_carrier_id }| ).
    ENDIF.
  ENDMETHOD.


  METHOD write_log.
    TRY.
        DATA(lv_uuid) = cl_system_uuid=>create_uuid_x16_static( ).
      CATCH cx_uuid_error INTO DATA(lx_uuid).
        RAISE EXCEPTION NEW zcx_12_02_flight_error( iv_text = `No UUID could be generated` previous = lx_uuid ).
    ENDTRY.

    INSERT ztb_12_01_log FROM @( VALUE #( log_uuid      = lv_uuid
                                          changed_at    = utclong_current( )
                                          changed_by    = cl_abap_context_info=>get_user_technical_name( )
                                          carrier_id    = is_booking-carrier_id
                                          connection_id = is_booking-connection_id
                                          flight_date   = is_booking-flight_date
                                          booking_id    = is_booking-booking_id
                                          action        = iv_action
                                          message       = iv_message ) ).
  ENDMETHOD.

ENDCLASS.
