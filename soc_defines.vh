// soc_defines.vh - Common definitions for RISC-V SoC (Verilog Header)

// ========================================================================
// System Parameters
// ========================================================================
`define SYS_CLK_HZ      100_000_000 // 100 MHz system clock (Basys3 onboard oscillator)
`define DATA_WIDTH      32
`define ADDR_WIDTH      32

// ========================================================================
// Memory Map
// ========================================================================
// Instruction Memory
`define IMEM_BASE       32'h0000_0000
`define IMEM_SIZE       32'h0000_4000  // 16KB
`define IMEM_MASK       32'h0000_3FFF

// Data Memory
`define DMEM_BASE       32'h1000_0000
`define DMEM_SIZE       32'h0000_4000  // 16KB
`define DMEM_MASK       32'h0000_3FFF

// Peripheral Base Addresses
`define PERIPH_BASE     32'h4000_0000
`define UART_BASE       32'h4000_0000
`define CTRL_BASE       32'h4000_2000
`define ECG_BASE        32'h4000_3000

// UART Register Offsets
`define UART_TX_DATA    8'h00
`define UART_RX_DATA    8'h04
`define UART_STATUS     8'h08
`define UART_CONTROL    8'h0C
`define UART_BAUD_DIV   8'h10

// ECG Accelerator Register Offsets
`define ECG_DATA_RAW    8'h00
`define ECG_DATA_FILT   8'h04
`define ECG_BPM         8'h08
`define ECG_THRESHOLD   8'h0C
`define ECG_CONTROL     8'h10


// ========================================================================
// RISC-V ISA Definitions
// ========================================================================

// Opcodes (bits [6:0])
`define OP_LUI          7'b0110111
`define OP_AUIPC        7'b0010111
`define OP_JAL          7'b1101111
`define OP_JALR         7'b1100111
`define OP_BRANCH       7'b1100011
`define OP_LOAD         7'b0000011
`define OP_STORE        7'b0100011
`define OP_ALUI         7'b0010011  // ALU immediate
`define OP_ALU          7'b0110011  // ALU register
`define OP_FENCE        7'b0001111
`define OP_SYSTEM       7'b1110011

// ALU Operations
`define ALU_ADD         4'b0000
`define ALU_SUB         4'b0001
`define ALU_SLL         4'b0010
`define ALU_SLT         4'b0011
`define ALU_SLTU        4'b0100
`define ALU_XOR         4'b0101
`define ALU_SRL         4'b0110
`define ALU_SRA         4'b0111
`define ALU_OR          4'b1000
`define ALU_AND         4'b1001
`define ALU_PASS        4'b1010  // Pass operand

// Branch Types (funct3)
`define BR_BEQ          3'b000
`define BR_BNE          3'b001
`define BR_BLT          3'b100
`define BR_BGE          3'b101
`define BR_BLTU         3'b110
`define BR_BGEU         3'b111

// Load/Store Types (funct3)
`define LS_BYTE         3'b000  // LB/SB
`define LS_HALF         3'b001  // LH/SH
`define LS_WORD         3'b010  // LW/SW
`define LS_BYTEU        3'b100  // LBU
`define LS_HALFU        3'b101  // LHU

// ========================================================================
// APB Bus Definitions
// ========================================================================

// APB Slave IDs
`define APB_SLAVE_UART  2'd0
`define APB_SLAVE_CTRL  2'd1
`define APB_SLAVE_ECG   2'd2
`define APB_SLAVE_NONE  2'd3
