// ============================================================================
// RISC-V SoC Top Level
// ============================================================================
// Connects:
//   - RISC-V Core (with APB master)
//   - APB Bus (decoder/router)
//   - UART Peripheral
//   - Control Registers
// ============================================================================

`include "soc_defines.vh"

module riscv_soc (
    input  wire clk,
    input  wire rst_n,

    // UART external interface (CPU-driven)
    output wire uart_tx,
    input  wire uart_rx,

    // Debug/Status outputs
    output wire [7:0] status_leds,

    // ECG Analog Input (from AD8232)
    input  wire        v_p,
    input  wire        v_n
);

    // ========================================================================
    // APB Bus Signals
    // ========================================================================
    
    // Master (CPU) side
    wire [31:0] apb_paddr;
    wire        apb_pwrite;
    wire [31:0] apb_pwdata;
    wire        apb_psel;
    wire        apb_penable;
    wire [31:0] apb_prdata;
    wire        apb_pready;
    wire        apb_pslverr;
    
    // UART slave signals
    wire        uart_psel;
    wire        uart_penable;
    wire        uart_pwrite;
    wire [31:0] uart_paddr;
    wire [31:0] uart_pwdata;
    wire [31:0] uart_prdata;
    wire        uart_pready;
    wire        uart_pslverr;
    
    // Control registers slave signals
    wire        ctrl_psel;
    wire        ctrl_penable;
    wire        ctrl_pwrite;
    wire [31:0] ctrl_paddr;
    wire [31:0] ctrl_pwdata;
    wire [31:0] ctrl_prdata;
    wire        ctrl_pready;
    wire        ctrl_pslverr;
    
    // ECG slave signals
    wire        ecg_psel;
    wire        ecg_penable;
    wire        ecg_pwrite;
    wire [31:0] ecg_paddr;
    wire [31:0] ecg_pwdata;
    wire [31:0] ecg_prdata;
    wire        ecg_pready;
    wire        ecg_pslverr;
    
    // ========================================================================
    // RISC-V Core with APB Master
    // ========================================================================
    
    riscv_core_apb cpu (
        .clk(clk),
        .rst_n(rst_n),
        
        // APB Master interface
        .apb_paddr(apb_paddr),
        .apb_pwrite(apb_pwrite),
        .apb_pwdata(apb_pwdata),
        .apb_psel(apb_psel),
        .apb_penable(apb_penable),
        .apb_prdata(apb_prdata),
        .apb_pready(apb_pready),
        .apb_pslverr(apb_pslverr)
    );
    
    // ========================================================================
    // APB Bus (Decoder/Router)
    // ========================================================================
    
    apb_bus bus (
        // Master interface (from CPU)
        .m_apb_paddr(apb_paddr),
        .m_apb_pwrite(apb_pwrite),
        .m_apb_pwdata(apb_pwdata),
        .m_apb_psel(apb_psel),
        .m_apb_penable(apb_penable),
        .m_apb_prdata(apb_prdata),
        .m_apb_pready(apb_pready),
        .m_apb_pslverr(apb_pslverr),
        
        // UART slave
        .uart_psel(uart_psel),
        .uart_penable(uart_penable),
        .uart_pwrite(uart_pwrite),
        .uart_paddr(uart_paddr),
        .uart_pwdata(uart_pwdata),
        .uart_prdata(uart_prdata),
        .uart_pready(uart_pready),
        .uart_pslverr(uart_pslverr),
        
        // Control registers slave
        .ctrl_psel(ctrl_psel),
        .ctrl_penable(ctrl_penable),
        .ctrl_pwrite(ctrl_pwrite),
        .ctrl_paddr(ctrl_paddr),
        .ctrl_pwdata(ctrl_pwdata),
        .ctrl_prdata(ctrl_prdata),
        .ctrl_pready(ctrl_pready),
        .ctrl_pslverr(ctrl_pslverr),
        
        // ECG slave
        .ecg_psel(ecg_psel),
        .ecg_penable(ecg_penable),
        .ecg_pwrite(ecg_pwrite),
        .ecg_paddr(ecg_paddr),
        .ecg_pwdata(ecg_pwdata),
        .ecg_prdata(ecg_prdata),
        .ecg_pready(ecg_pready),
        .ecg_pslverr(ecg_pslverr)
    );
    
    // ========================================================================
    // UART Peripheral
    // ========================================================================
    
    uart_apb_slave uart (
        .clk(clk),
        .rst_n(rst_n),
        
        // APB interface
        .apb_psel(uart_psel),
        .apb_penable(uart_penable),
        .apb_pwrite(uart_pwrite),
        .apb_paddr(uart_paddr),
        .apb_pwdata(uart_pwdata),
        .apb_prdata(uart_prdata),
        .apb_pready(uart_pready),
        .apb_pslverr(uart_pslverr),
        
        // UART hardware interface
        .uart_tx(uart_tx),
        .uart_rx(uart_rx)
    );
    
    // ========================================================================
    // Control Registers
    // ========================================================================
    
    ctrl_regs_apb_slave ctrl (
        .clk(clk),
        .rst_n(rst_n),
        
        // APB interface
        .apb_psel(ctrl_psel),
        .apb_penable(ctrl_penable),
        .apb_pwrite(ctrl_pwrite),
        .apb_paddr(ctrl_paddr),
        .apb_pwdata(ctrl_pwdata),
        .apb_prdata(ctrl_prdata),
        .apb_pready(ctrl_pready),
        .apb_pslverr(ctrl_pslverr),
        
        // Status outputs
        .status_leds(status_leds)
    );
    
    // ========================================================================
    // ECG Accelerator (Pan-Tompkins)
    // ========================================================================
    
    ecg_accelerator_apb ecg_acc (
        .clk(clk),
        .rst_n(rst_n),
        
        // APB interface
        .apb_psel(ecg_psel),
        .apb_penable(ecg_penable),
        .apb_pwrite(ecg_pwrite),
        .apb_paddr(ecg_paddr),
        .apb_pwdata(ecg_pwdata),
        .apb_prdata(ecg_prdata),
        .apb_pready(ecg_pready),
        .apb_pslverr(ecg_pslverr),
        
        // Analog interface
        .v_p(v_p),
        .v_n(v_n)
    );

endmodule


// ============================================================================
// Peripheral Stubs (Minimal Implementation)
// ============================================================================

// ----------------------------------------------------------------------------
// UART APB Slave (Functional TX stub for simulation)
// ----------------------------------------------------------------------------
module uart_apb_slave (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        apb_psel,
    input  wire        apb_penable,
    input  wire        apb_pwrite,
    input  wire [31:0] apb_paddr,
    input  wire [31:0] apb_pwdata,
    output reg  [31:0] apb_prdata,
    output wire        apb_pready,
    output wire        apb_pslverr,
    output reg         uart_tx,
    input  wire        uart_rx
);
    // Simple stub - always ready, no errors
    assign apb_pready = 1'b1;
    assign apb_pslverr = 1'b0;
    
    // UART state
    reg [9:0] tx_shift;    // {stop, data[7:0], start}
    reg [3:0] tx_bit_cnt;
    reg       tx_busy;
    
    // Hardware baud: 100MHz / 115200 ≈ 868
    localparam BAUD_DIV = 868;
    reg [11:0] tx_baud_cnt; // Increased bit width for 868
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            uart_tx      <= 1'b1;
            tx_shift     <= 10'h3FF;
            tx_bit_cnt   <= 4'd0;
            tx_baud_cnt  <= 12'd0;
            tx_busy      <= 1'b0;
        end else begin
            if (!tx_busy) begin
                if (apb_psel && apb_penable && apb_pwrite && (apb_paddr[7:0] == 8'h00)) begin
                    tx_shift    <= {1'b1, apb_pwdata[7:0], 1'b0};
                    tx_busy     <= 1'b1;
                    tx_bit_cnt  <= 4'd10;
                    tx_baud_cnt <= BAUD_DIV - 1;
                end
            end else begin
                if (tx_baud_cnt == 0) begin
                    if (tx_bit_cnt > 0) begin
                        uart_tx     <= tx_shift[0];
                        tx_shift    <= {1'b1, tx_shift[9:1]};
                        tx_bit_cnt  <= tx_bit_cnt - 1;
                        tx_baud_cnt <= BAUD_DIV - 1;
                    end else begin
                        tx_busy <= 1'b0;
                        uart_tx <= 1'b1;
                    end
                end else begin
                    tx_baud_cnt <= tx_baud_cnt - 1;
                end
            end
        end
    end
    
    always @(*) begin
        apb_prdata = 32'h0;
        if (apb_psel && !apb_pwrite) begin
            case (apb_paddr[7:0])
                8'h08: apb_prdata = {31'h0, !tx_busy}; // bit 0: ready
                default: apb_prdata = 32'h0;
            endcase
        end
    end
endmodule

// ----------------------------------------------------------------------------
// Control Registers APB Slave (Stub)
// ----------------------------------------------------------------------------
module ctrl_regs_apb_slave (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        apb_psel,
    input  wire        apb_penable,
    input  wire        apb_pwrite,
    input  wire [31:0] apb_paddr,
    input  wire [31:0] apb_pwdata,
    output reg  [31:0] apb_prdata,
    output wire        apb_pready,
    output wire        apb_pslverr,
    output reg  [7:0]  status_leds
);
    assign apb_pready = 1'b1;
    assign apb_pslverr = 1'b0;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            status_leds <= 8'h0;
        end else if (apb_psel && apb_penable && apb_pwrite) begin
            case (apb_paddr[7:0])
                8'h00: status_leds <= apb_pwdata[7:0];
            endcase
        end
    end
    
    always @(*) begin
        apb_prdata = 32'h0;
        if (apb_psel && !apb_pwrite) begin
            case (apb_paddr[7:0])
                8'h00: apb_prdata = {24'h0, status_leds};
                default: apb_prdata = 32'h0;
            endcase
        end
    end
endmodule
