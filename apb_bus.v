// ============================================================================
// APB Bus Decoder/Router
// ============================================================================
// Routes APB transactions to appropriate peripheral based on address
//
// Memory Map:
//   0x4000_0000 - 0x4000_0FFF : UART
//   0x4000_2000 - 0x4000_2FFF : Control Registers
// ============================================================================

`include "soc_defines.vh"

module apb_bus (
    // APB Master interface (from CPU)
    input  wire [31:0] m_apb_paddr,
    input  wire        m_apb_pwrite,
    input  wire [31:0] m_apb_pwdata,
    input  wire        m_apb_psel,
    input  wire        m_apb_penable,
    output reg  [31:0] m_apb_prdata,
    output wire        m_apb_pready,
    output wire        m_apb_pslverr,
    
    // UART Slave interface
    output wire        uart_psel,
    output wire        uart_penable,
    output wire        uart_pwrite,
    output wire [31:0] uart_paddr,
    output wire [31:0] uart_pwdata,
    input  wire [31:0] uart_prdata,
    input  wire        uart_pready,
    input  wire        uart_pslverr,
    
    // Control Registers Slave interface
    output wire        ctrl_psel,
    output wire        ctrl_penable,
    output wire        ctrl_pwrite,
    output wire [31:0] ctrl_paddr,
    output wire [31:0] ctrl_pwdata,
    input  wire [31:0] ctrl_prdata,
    input  wire        ctrl_pready,
    input  wire        ctrl_pslverr,
    
    // ECG Accelerator Slave interface
    output wire        ecg_psel,
    output wire        ecg_penable,
    output wire        ecg_pwrite,
    output wire [31:0] ecg_paddr,
    output wire [31:0] ecg_pwdata,
    input  wire [31:0] ecg_prdata,
    input  wire        ecg_pready,
    input  wire        ecg_pslverr
);

    // ========================================================================
    // Address Decode
    // ========================================================================
    
    wire uart_selected = (m_apb_paddr[31:12] == 20'h40000);  // 0x4000_0xxx
    wire ctrl_selected = (m_apb_paddr[31:12] == 20'h40002);  // 0x4000_2xxx
    wire ecg_selected  = (m_apb_paddr[31:12] == 20'h40003);  // 0x4000_3xxx
    
    // ========================================================================
    // Route Signals to Selected Peripheral
    // ========================================================================
    
    // UART
    assign uart_psel    = m_apb_psel && uart_selected;
    assign uart_penable = m_apb_penable;
    assign uart_pwrite  = m_apb_pwrite;
    assign uart_paddr   = m_apb_paddr;
    assign uart_pwdata  = m_apb_pwdata;
    
    // Control Registers
    assign ctrl_psel    = m_apb_psel && ctrl_selected;
    assign ctrl_penable = m_apb_penable;
    assign ctrl_pwrite  = m_apb_pwrite;
    assign ctrl_paddr   = m_apb_paddr;
    assign ctrl_pwdata  = m_apb_pwdata;
    
    // ECG Accelerator
    assign ecg_psel     = m_apb_psel && ecg_selected;
    assign ecg_penable  = m_apb_penable;
    assign ecg_pwrite   = m_apb_pwrite;
    assign ecg_paddr    = m_apb_paddr;
    assign ecg_pwdata   = m_apb_pwdata;
    
    // ========================================================================
    // Multiplex Read Data from Peripherals
    // ========================================================================
    
    always @(*) begin
        case (1'b1)
            uart_selected: m_apb_prdata = uart_prdata;
            ctrl_selected: m_apb_prdata = ctrl_prdata;
            ecg_selected:  m_apb_prdata = ecg_prdata;
            default:       m_apb_prdata = 32'hDEADBEEF;  // Invalid address
        endcase
    end
    
    // ========================================================================
    // Multiplex Ready and Error Signals
    // ========================================================================
    
    assign m_apb_pready = uart_selected ? uart_pready :
                          ctrl_selected ? ctrl_pready :
                          ecg_selected  ? ecg_pready  :
                          1'b1;  // Default ready for invalid address
    
    assign m_apb_pslverr = uart_selected ? uart_pslverr :
                           ctrl_selected ? ctrl_pslverr :
                           ecg_selected  ? ecg_pslverr  :
                           1'b1;  // Error for invalid address

endmodule
