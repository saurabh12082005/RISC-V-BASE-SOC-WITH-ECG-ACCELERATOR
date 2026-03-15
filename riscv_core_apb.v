// ============================================================================
// RISC-V Core with APB Master Interface
// ============================================================================
// This module wraps the existing riscv_core_single_file and adds APB master
// interface for peripheral access
// ============================================================================

`include "soc_defines.vh"

module riscv_core_apb (
    input  wire clk,
    input  wire rst_n,
    
    // APB Master interface
    output reg  [31:0] apb_paddr,
    output reg         apb_pwrite,
    output reg  [31:0] apb_pwdata,
    output reg         apb_psel,
    output reg         apb_penable,
    input  wire [31:0] apb_prdata,
    input  wire        apb_pready,
    input  wire        apb_pslverr
);

    // ========================================================================
    // Instantiate Original RISC-V Core
    // ========================================================================
    
    // Core internal signals (exposed for APB interface)
    wire [31:0] mem_alu_result;
    wire        mem_mem_read;
    wire        mem_mem_write;
    wire [31:0] mem_rs2_data;
    
    // APB state machine
    reg [1:0] apb_state;
    localparam APB_IDLE   = 2'b00;
    localparam APB_SETUP  = 2'b01;
    localparam APB_ACCESS = 2'b10;
    
    // Peripheral access detection
    wire is_peripheral_access = (mem_alu_result >= `PERIPH_BASE) && 
                                (mem_alu_result < 32'h5000_0000);
    

    // APB transfer active flag
    reg apb_transfer_active;
    
    // ========================================================================
    // APB Master State Machine
    // ========================================================================
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            apb_state          <= APB_IDLE;
            apb_psel           <= 1'b0;
            apb_penable        <= 1'b0;
            apb_pwrite         <= 1'b0;
            apb_paddr          <= 32'h0;
            apb_pwdata         <= 32'h0;
            apb_transfer_active <= 1'b0;
        end else begin
            case (apb_state)
                APB_IDLE: begin
                    apb_penable <= 1'b0;
                    apb_transfer_active <= 1'b0;
                    
                    // Start APB transfer if accessing peripheral
                    if (is_peripheral_access && (mem_mem_read || mem_mem_write)) begin
                        apb_state  <= APB_SETUP;
                        apb_psel   <= 1'b1;
                        apb_pwrite <= mem_mem_write;
                        apb_paddr  <= mem_alu_result;
                        apb_pwdata <= mem_rs2_data;
                        apb_transfer_active <= 1'b1;
                    end
                end
                
                APB_SETUP: begin
                    // Move to ACCESS phase
                    apb_state   <= APB_ACCESS;
                    apb_penable <= 1'b1;
                end
                
                APB_ACCESS: begin
                    if (apb_pready) begin
                        // Transfer complete
                        apb_state   <= APB_IDLE;
                        apb_psel    <= 1'b0;
                        apb_penable <= 1'b0;
                        apb_transfer_active <= 1'b0;
                    end
                    // else: wait for peripheral to assert PREADY
                end
                
                default: begin
                    apb_state <= APB_IDLE;
                end
            endcase
        end
    end
    
    // ========================================================================
    // Memory Read Data Multiplexer
    // ========================================================================
    
    // APB peripheral read data — returned to the CPU when is_peripheral_access=1
    // (mux between DMEM and APB data now happens inside riscv_core_single_file)
    wire [31:0] final_mem_read_data = apb_prdata;
    
    // ========================================================================
    // RISC-V Core Instance
    // ========================================================================

    riscv_core_single_file core (
        .clk                 (clk),
        .rst_n               (rst_n),

        // MEM-stage outputs → drive APB master state machine
        .mem_alu_result_out  (mem_alu_result),
        .mem_mem_read_out    (mem_mem_read),
        .mem_mem_write_out   (mem_mem_write),
        .mem_rs2_data_out    (mem_rs2_data),

        // APB peripheral read data → replaces DMEM read when peripheral_access=1
        .mem_read_data_ext   (final_mem_read_data),
        .peripheral_access   (is_peripheral_access),
        .stall_ext           (apb_transfer_active)
    );

endmodule
