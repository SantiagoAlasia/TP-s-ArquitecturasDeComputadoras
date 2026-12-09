`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
// Company: UNC
// Module Name: Error_Controller 
// Project Name: TP3
// Description: Modulo encargado del manejo de errores que puedan ocurrir en la Debug Unit 
//              Para mostrar los errores se cuenta con 2 metodos:
//                  1. Mediante los LED's de la placa. (Cada led tiene asociado un error)
//                  2. Para el envio de los errores a la TUI, se utiliza el modulo Serializer.
//                     Las flags viajan junto a las demas flags que recopila el serializer.
//////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////

module Error_Controller
#(
    parameter NB_ERROR = 6                         // Num. de errores considerados
)
(
    // Entradas
    input  wire                     i_clk,
    input  wire                     i_reset,
    input  wire                     i_clear,       // opcional: apaga los LEDs (botón de la Basys 3)
    input  wire                     i_dump_req,    // el Serializer captura en este ciclo
    
    // Señales de error proveniente de los otros modulos de la Debug Unit
    input  wire                     i_error_unknown_cmd,
    input  wire                     i_error_bad_len,
    input  wire                     i_error_load_timeout,
    input  wire                     i_error_no_program,
    input  wire                     i_error_loader_busy,
    input  wire                     i_error_program_in_dump,
        
    // Salidas
    output wire [NB_ERROR - 1 : 0]   o_leds,            
    output wire [NB_ERROR - 1 : 0]   o_error_flags       
     
);
    reg  [NB_ERROR - 1 : 0] error_pending;   // se informa en el proximo dump y se borra
    reg  [NB_ERROR - 1 : 0] error_leds;      // persistente haste que se presione el boton clear

    wire [NB_ERROR - 1 : 0] error_pulses = { i_error_program_in_dump, i_error_loader_busy, i_error_no_program,
                                             i_error_load_timeout, i_error_bad_len, i_error_unknown_cmd };

    always @(posedge i_clk)
    begin
        if (i_reset)
            begin
                error_pending <= {(NB_ERROR){1'b0}};
                error_leds <= {(NB_ERROR){1'b0}};
            end
        else
            begin
                error_pending <= (error_pending & ~{NB_ERROR{i_dump_req}}) | error_pulses;      // Si se hace una solicitud de dump (i_dump_req) -> Se resetea los flags de error
                                                                                                // Si no se hace la solicitud, simplemente levanta la flag del error nuevo 
                error_leds    <= (i_clear ? {NB_ERROR{1'b0}} : error_leds) | error_pulses;      // Si se presiona el boton -> Se resetean los leds (Con i_dump_req no los podemos ver)
            end
    end
    
    assign o_leds = error_leds;
    assign o_error_flags = error_pending;
    
endmodule
