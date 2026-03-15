// ============================================================================
// RISC-V RV32I 5-Stage Pipelined Core - Single File Implementation
// ============================================================================
// This file contains the complete RISC-V core with all submodules inline
// for easier understanding and reference.
//
// Pipeline Stages:
//   1. IF  - Instruction Fetch
//   2. ID  - Instruction Decode
//   3. EX  - Execute
//   4. MEM - Memory Access
//   5. WB  - Write Back
//
// Features:
//   - Full RV32I instruction set support
//   - Data forwarding for hazard mitigation
//   - Load-use hazard detection with stalling
//   - Branch/jump target calculation in EX stage
// ============================================================================

`include "soc_defines.vh"

// ============================================================================
// TOP MODULE: riscv_core_single_file
// ============================================================================
module riscv_core_single_file (
    input  wire clk,
    input  wire rst_n,

    // ── APB peripheral interface (driven from MEM stage) ────────────────────
    output wire [31:0] mem_alu_result_out,  // MEM-stage address
    output wire        mem_mem_read_out,    // MEM-stage load enable
    output wire        mem_mem_write_out,   // MEM-stage store enable
    output wire [31:0] mem_rs2_data_out,    // MEM-stage store data
    input  wire [31:0] mem_read_data_ext,   // APB peripheral read data
    input  wire        peripheral_access,   // =1 when address targets a peripheral
    input  wire        stall_ext            // External stall (e.g. from APB bus)
);

    // ========================================================================
    // SIGNAL DECLARATIONS
    // ========================================================================
    
    // ------------------------------------------------------------------------
    // IF Stage Signals
    // ------------------------------------------------------------------------
    wire [31:0] pc;
    wire [31:0] pc_next;
    wire [31:0] if_instruction;
    
    // ------------------------------------------------------------------------
    // IF/ID Pipeline Register Signals
    // ------------------------------------------------------------------------
    wire [31:0] id_pc;
    wire [31:0] id_instruction;
    
    // ------------------------------------------------------------------------
    // ID Stage Signals
    // ------------------------------------------------------------------------
    wire [6:0]  id_opcode;
    wire [4:0]  id_rd, id_rs1, id_rs2;
    wire [2:0]  id_funct3;
    wire [6:0]  id_funct7;
    wire        id_reg_write, id_mem_read, id_mem_write;
    wire        id_branch, id_jump, id_alu_src, id_alu_pc_src;
    wire [1:0]  id_result_src;
    wire [3:0]  id_alu_op;
    wire [2:0]  id_imm_type;
    wire [31:0] id_rs1_data, id_rs2_data;
    wire [31:0] id_immediate;
    wire        id_is_jalr;
    
    assign id_is_jalr = (id_opcode == `OP_JALR);
    
    // ------------------------------------------------------------------------
    // ID/EX Pipeline Register Signals
    // ------------------------------------------------------------------------
    wire        ex_reg_write, ex_mem_read, ex_mem_write;
    wire        ex_branch, ex_jump, ex_alu_src, ex_alu_pc_src;
    wire [1:0]  ex_result_src;
    wire [3:0]  ex_alu_op;
    wire [2:0]  ex_funct3;
    wire [31:0] ex_pc, ex_rs1_data, ex_rs2_data, ex_immediate;
    wire [4:0]  ex_rs1, ex_rs2, ex_rd;
    wire        ex_is_jalr;
    
    // ------------------------------------------------------------------------
    // EX Stage Signals
    // ------------------------------------------------------------------------
    wire [31:0] ex_alu_operand_a, ex_alu_operand_b;
    wire [31:0] ex_alu_result;
    wire        ex_alu_zero, ex_alu_negative, ex_alu_carry, ex_alu_overflow;
    wire        ex_branch_taken;
    wire [31:0] ex_branch_target;
    wire [31:0] ex_pc_plus_4;
    wire [1:0]  forward_a, forward_b;
    wire [31:0] ex_forward_rs1, ex_forward_rs2;
    
    assign ex_pc_plus_4 = ex_pc + 4;
    
    // Forwarding muxes
    assign ex_forward_rs1 = (forward_a == 2'b01) ? mem_alu_result :
                            (forward_a == 2'b10) ? wb_write_data :
                            ex_rs1_data;
    
    assign ex_forward_rs2 = (forward_b == 2'b01) ? mem_alu_result :
                            (forward_b == 2'b10) ? wb_write_data :
                            ex_rs2_data;
    
    // ALU operand selection
    assign ex_alu_operand_a = ex_alu_pc_src ? ex_pc : ex_forward_rs1;
    assign ex_alu_operand_b = ex_alu_src ? ex_immediate : ex_forward_rs2;
    
    // ------------------------------------------------------------------------
    // EX/MEM Pipeline Register Signals
    // ------------------------------------------------------------------------
    wire        mem_reg_write, mem_mem_read, mem_mem_write;
    wire [1:0]  mem_result_src;
    wire [2:0]  mem_funct3;
    wire [31:0] mem_alu_result, mem_rs2_data;

    // Drive APB output ports from MEM-stage pipeline signals
    assign mem_alu_result_out = mem_alu_result;
    assign mem_mem_read_out   = mem_mem_read;
    assign mem_mem_write_out  = mem_mem_write;
    assign mem_rs2_data_out   = mem_rs2_data;
    wire [4:0]  mem_rd;
    wire [31:0] mem_pc_plus_4;
    
    // ------------------------------------------------------------------------
    // MEM Stage Signals
    // ------------------------------------------------------------------------
    wire [31:0] mem_read_data;
    
    // ------------------------------------------------------------------------
    // MEM/WB Pipeline Register Signals
    // ------------------------------------------------------------------------
    wire        wb_reg_write;
    wire [1:0]  wb_result_src;
    wire [31:0] wb_alu_result, wb_read_data;
    wire [4:0]  wb_rd;
    wire [31:0] wb_pc_plus_4;
    
    // ------------------------------------------------------------------------
    // WB Stage Signals
    // ------------------------------------------------------------------------
    wire [31:0] wb_write_data;
    
    // Write-back data mux
    assign wb_write_data = (wb_result_src == 2'b01) ? wb_read_data :
                           (wb_result_src == 2'b10) ? wb_pc_plus_4 :
                           wb_alu_result;
    
    // ------------------------------------------------------------------------
    // Hazard Detection Signals
    // ------------------------------------------------------------------------
    wire stall, flush_if_id, flush_id_ex;

    // ========================================================================
    // SUBMODULE IMPLEMENTATIONS (INLINE)
    // ========================================================================
    
    // ========================================================================
    // 1. PROGRAM COUNTER
    // ========================================================================
    reg [31:0] pc_reg;
    assign pc = pc_reg;
    assign pc_next = ex_branch_taken ? ex_branch_target : (pc + 4);
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc_reg <= 32'h0000_0000;
        end else if (!stall) begin
            pc_reg <= pc_next;
        end
    end
    
    // ========================================================================
    // 2. INSTRUCTION MEMORY
    // ========================================================================
    parameter IMEM_SIZE = 4096;  // 4KB = 1024 words
    
    reg [31:0] imem [0:IMEM_SIZE-1];
    wire [31:0] imem_word_addr = pc[31:2];
    
    assign if_instruction = (imem_word_addr < IMEM_SIZE) ? imem[imem_word_addr] : 32'h0000_0013;
    
    // Load instruction memory from hex file (synthesized to Block RAM by Vivado/Quartus)
    // firmware.hex contains the test program in $readmemh format (one 32-bit word per line)
    initial $readmemh("firmware.hex", imem);
    
    // ========================================================================
    // 3. IF/ID PIPELINE REGISTER
    // ========================================================================
    reg [31:0] ifid_pc;
    reg [31:0] ifid_instruction;
    
    assign id_pc = ifid_pc;
    assign id_instruction = ifid_instruction;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ifid_pc          <= 32'h0;
            ifid_instruction <= 32'h0000_0013;  // NOP
        end else if (flush_if_id) begin
            ifid_pc          <= 32'h0;
            ifid_instruction <= 32'h0000_0013;  // NOP
        end else if (!stall) begin
            ifid_pc          <= pc;
            ifid_instruction <= if_instruction;
        end
    end
    
    // ========================================================================
    // 4. INSTRUCTION DECODER
    // ========================================================================
    assign id_opcode = id_instruction[6:0];
    assign id_rd     = id_instruction[11:7];
    assign id_rs1    = id_instruction[19:15];
    assign id_rs2    = id_instruction[24:20];
    assign id_funct3 = id_instruction[14:12];
    assign id_funct7 = id_instruction[31:25];
    
    // Immediate type encoding
    localparam IMM_I = 3'b000;
    localparam IMM_S = 3'b001;
    localparam IMM_B = 3'b010;
    localparam IMM_U = 3'b011;
    localparam IMM_J = 3'b100;
    
    reg        dec_reg_write, dec_mem_read, dec_mem_write;
    reg        dec_branch, dec_jump, dec_alu_src, dec_alu_pc_src;
    reg [1:0]  dec_result_src;
    reg [3:0]  dec_alu_op;
    reg [2:0]  dec_imm_type;
    
    assign id_reg_write   = dec_reg_write;
    assign id_mem_read    = dec_mem_read;
    assign id_mem_write   = dec_mem_write;
    assign id_branch      = dec_branch;
    assign id_jump        = dec_jump;
    assign id_alu_src     = dec_alu_src;
    assign id_alu_pc_src  = dec_alu_pc_src;
    assign id_result_src  = dec_result_src;
    assign id_alu_op      = dec_alu_op;
    assign id_imm_type    = dec_imm_type;
    
    always @(*) begin
        // Default values
        dec_reg_write  = 1'b0;
        dec_mem_read   = 1'b0;
        dec_mem_write  = 1'b0;
        dec_branch     = 1'b0;
        dec_jump       = 1'b0;
        dec_alu_src    = 1'b0;
        dec_alu_pc_src = 1'b0;
        dec_result_src = 2'b00;
        dec_alu_op     = `ALU_ADD;
        dec_imm_type   = IMM_I;
        
        case (id_opcode)
            `OP_LUI: begin
                dec_reg_write  = 1'b1;
                dec_alu_src    = 1'b1;
                dec_alu_op     = `ALU_PASS;
                dec_imm_type   = IMM_U;
            end
            
            `OP_AUIPC: begin
                dec_reg_write  = 1'b1;
                dec_alu_src    = 1'b1;
                dec_alu_pc_src = 1'b1;
                dec_alu_op     = `ALU_ADD;
                dec_imm_type   = IMM_U;
                dec_result_src = 2'b00;
            end
            
            `OP_JAL: begin
                dec_reg_write  = 1'b1;
                dec_jump       = 1'b1;
                dec_alu_pc_src = 1'b1;
                dec_alu_src    = 1'b1;
                dec_result_src = 2'b10;
                dec_imm_type   = IMM_J;
            end
            
            `OP_JALR: begin
                dec_reg_write  = 1'b1;
                dec_jump       = 1'b1;
                dec_alu_src    = 1'b1;
                dec_result_src = 2'b10;
                dec_imm_type   = IMM_I;
            end
            
            `OP_BRANCH: begin
                dec_branch     = 1'b1;
                dec_alu_src    = 1'b0;
                dec_imm_type   = IMM_B;
                dec_alu_op     = `ALU_SUB;
            end
            
            `OP_LOAD: begin
                dec_reg_write  = 1'b1;
                dec_mem_read   = 1'b1;
                dec_alu_src    = 1'b1;
                dec_alu_op     = `ALU_ADD;
                dec_result_src = 2'b01;
                dec_imm_type   = IMM_I;
            end
            
            `OP_STORE: begin
                dec_mem_write  = 1'b1;
                dec_alu_src    = 1'b1;
                dec_alu_op     = `ALU_ADD;
                dec_imm_type   = IMM_S;
            end
            
            `OP_ALUI: begin
                dec_reg_write  = 1'b1;
                dec_alu_src    = 1'b1;
                dec_imm_type   = IMM_I;
                
                case (id_funct3)
                    3'b000: dec_alu_op = `ALU_ADD;
                    3'b010: dec_alu_op = `ALU_SLT;
                    3'b011: dec_alu_op = `ALU_SLTU;
                    3'b100: dec_alu_op = `ALU_XOR;
                    3'b110: dec_alu_op = `ALU_OR;
                    3'b111: dec_alu_op = `ALU_AND;
                    3'b001: dec_alu_op = `ALU_SLL;
                    3'b101: dec_alu_op = (id_funct7[5]) ? `ALU_SRA : `ALU_SRL;
                    default: dec_alu_op = `ALU_ADD;
                endcase
            end
            
            `OP_ALU: begin
                dec_reg_write  = 1'b1;
                dec_alu_src    = 1'b0;
                
                case (id_funct3)
                    3'b000: dec_alu_op = (id_funct7[5]) ? `ALU_SUB : `ALU_ADD;
                    3'b001: dec_alu_op = `ALU_SLL;
                    3'b010: dec_alu_op = `ALU_SLT;
                    3'b011: dec_alu_op = `ALU_SLTU;
                    3'b100: dec_alu_op = `ALU_XOR;
                    3'b101: dec_alu_op = (id_funct7[5]) ? `ALU_SRA : `ALU_SRL;
                    3'b110: dec_alu_op = `ALU_OR;
                    3'b111: dec_alu_op = `ALU_AND;
                    default: dec_alu_op = `ALU_ADD;
                endcase
            end
            
            default: begin
                dec_reg_write  = 1'b0;
            end
        endcase
    end
    
    // ========================================================================
    // 5. REGISTER FILE
    // ========================================================================
    reg [31:0] registers [0:31];
    
    // Initialize registers
    integer j;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (j = 0; j < 32; j = j + 1) begin
                registers[j] <= 32'h0;
            end
        end else if (wb_reg_write && wb_rd != 5'b0) begin
            registers[wb_rd] <= wb_write_data;
        end
    end
    
    // Read ports with internal forwarding
    assign id_rs1_data = (id_rs1 == 5'b0) ? 32'h0 :
                         (wb_reg_write && (id_rs1 == wb_rd)) ? wb_write_data :
                         registers[id_rs1];
    
    assign id_rs2_data = (id_rs2 == 5'b0) ? 32'h0 :
                         (wb_reg_write && (id_rs2 == wb_rd)) ? wb_write_data :
                         registers[id_rs2];
    
    // ========================================================================
    // 6. IMMEDIATE GENERATOR
    // ========================================================================
    reg [31:0] imm_gen_out;
    assign id_immediate = imm_gen_out;
    
    always @(*) begin
        case (id_imm_type)
            IMM_I: begin
                imm_gen_out = {{20{id_instruction[31]}}, id_instruction[31:20]};
            end
            
            IMM_S: begin
                imm_gen_out = {{20{id_instruction[31]}}, id_instruction[31:25], id_instruction[11:7]};
            end
            
            IMM_B: begin
                imm_gen_out = {{19{id_instruction[31]}}, id_instruction[31], id_instruction[7], 
                             id_instruction[30:25], id_instruction[11:8], 1'b0};
            end
            
            IMM_U: begin
                imm_gen_out = {id_instruction[31:12], 12'b0};
            end
            
            IMM_J: begin
                imm_gen_out = {{11{id_instruction[31]}}, id_instruction[31], id_instruction[19:12], 
                             id_instruction[20], id_instruction[30:21], 1'b0};
            end
            
            default: begin
                imm_gen_out = 32'h0;
            end
        endcase
    end
    
    // ========================================================================
    // 7. HAZARD DETECTION UNIT
    // ========================================================================
    reg haz_stall, haz_flush_id_ex, haz_flush_if_id;
    
    assign stall       = haz_stall;
    assign flush_id_ex = haz_flush_id_ex;
    assign flush_if_id = haz_flush_if_id;
    
    always @(*) begin
        haz_stall       = 1'b0;
        haz_flush_id_ex = 1'b0;
        haz_flush_if_id = 1'b0;
        
        // Load-use hazard detection
        if (ex_mem_read && 
            ((ex_rd == id_rs1) || (ex_rd == id_rs2)) &&
            (ex_rd != 5'b0)) begin
            haz_stall       = 1'b1;
            haz_flush_id_ex = 1'b1;
        end
        
        // External stall (e.g. waiting for APB)
        if (stall_ext) begin
            haz_stall = 1'b1;
        end
        
        // Control hazard (branch/jump taken)
        if (ex_branch_taken) begin
            haz_flush_if_id = 1'b1;
            haz_flush_id_ex = 1'b1;
        end
    end
    
    // ========================================================================
    // 8. ID/EX PIPELINE REGISTER
    // ========================================================================
    reg        idex_reg_write, idex_mem_read, idex_mem_write;
    reg        idex_branch, idex_jump, idex_alu_src, idex_alu_pc_src;
    reg [1:0]  idex_result_src;
    reg [3:0]  idex_alu_op;
    reg [2:0]  idex_funct3;
    reg [31:0] idex_pc, idex_rs1_data, idex_rs2_data, idex_immediate;
    reg [4:0]  idex_rs1, idex_rs2, idex_rd;
    reg        idex_is_jalr;
    
    assign ex_reg_write   = idex_reg_write;
    assign ex_mem_read    = idex_mem_read;
    assign ex_mem_write   = idex_mem_write;
    assign ex_branch      = idex_branch;
    assign ex_jump        = idex_jump;
    assign ex_alu_src     = idex_alu_src;
    assign ex_alu_pc_src  = idex_alu_pc_src;
    assign ex_result_src  = idex_result_src;
    assign ex_alu_op      = idex_alu_op;
    assign ex_funct3      = idex_funct3;
    assign ex_pc         = idex_pc;
    assign ex_rs1_data   = idex_rs1_data;
    assign ex_rs2_data   = idex_rs2_data;
    assign ex_immediate  = idex_immediate;
    assign ex_rs1        = idex_rs1;
    assign ex_rs2        = idex_rs2;
    assign ex_rd         = idex_rd;
    assign ex_is_jalr    = idex_is_jalr;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || flush_id_ex) begin
            idex_reg_write  <= 1'b0;
            idex_mem_read   <= 1'b0;
            idex_mem_write  <= 1'b0;
            idex_branch     <= 1'b0;
            idex_jump       <= 1'b0;
            idex_result_src <= 2'b00;
            idex_alu_op     <= 4'b0000;
            idex_funct3     <= 3'b000;
            idex_pc         <= 32'h0;
            idex_rs1_data   <= 32'h0;
            idex_rs2_data   <= 32'h0;
            idex_immediate  <= 32'h0;
            idex_rs1        <= 5'b0;
            idex_rs2        <= 5'b0;
            idex_rd         <= 5'b0;
            idex_alu_src    <= 1'b0;
            idex_alu_pc_src <= 1'b0;
            idex_is_jalr    <= 1'b0;
        end else if (!stall) begin
            idex_reg_write  <= id_reg_write;
            idex_mem_read   <= id_mem_read;
            idex_mem_write  <= id_mem_write;
            idex_branch     <= id_branch;
            idex_jump       <= id_jump;
            idex_result_src <= id_result_src;
            idex_alu_op     <= id_alu_op;
            idex_funct3     <= id_funct3;
            idex_pc         <= id_pc;
            idex_rs1_data   <= id_rs1_data;
            idex_rs2_data   <= id_rs2_data;
            idex_immediate  <= id_immediate;
            idex_rs1        <= id_rs1;
            idex_rs2        <= id_rs2;
            idex_rd         <= id_rd;
            idex_alu_src    <= id_alu_src;
            idex_alu_pc_src <= id_alu_pc_src;
            idex_is_jalr    <= id_is_jalr;
        end
    end
    
    // ========================================================================
    // 9. FORWARDING UNIT
    // ========================================================================
    reg [1:0] fwd_a, fwd_b;
    
    assign forward_a = fwd_a;
    assign forward_b = fwd_b;
    
    always @(*) begin
        fwd_a = 2'b00;
        fwd_b = 2'b00;
        
        // EX hazard (forward from MEM stage)
        if (mem_reg_write && (mem_rd != 5'b0) && (mem_rd == ex_rs1)) begin
            fwd_a = 2'b01;
        end
        // MEM hazard (forward from WB stage)
        else if (wb_reg_write && (wb_rd != 5'b0) && (wb_rd == ex_rs1)) begin
            fwd_a = 2'b10;
        end
        
        // Same for operand B
        if (mem_reg_write && (mem_rd != 5'b0) && (mem_rd == ex_rs2)) begin
            fwd_b = 2'b01;
        end
        else if (wb_reg_write && (wb_rd != 5'b0) && (wb_rd == ex_rs2)) begin
            fwd_b = 2'b10;
        end
    end
    
    // ========================================================================
    // 10. ALU (RV32ALU)
    // ========================================================================
    wire [31:0] alu_sum, alu_diff;
    wire [4:0]  alu_shamt;
    wire        alu_cout, alu_ovf;
    
    assign alu_shamt = ex_alu_operand_b[4:0];
    assign {alu_cout, alu_sum} = {1'b0, ex_alu_operand_a} + {1'b0, ex_alu_operand_b};
    assign alu_diff = ex_alu_operand_a - ex_alu_operand_b;
    assign alu_ovf = (ex_alu_operand_a[31] == ex_alu_operand_b[31]) && (alu_sum[31] != ex_alu_operand_a[31]);
    
    reg [31:0] alu_result_reg;
    reg        alu_overflow_reg, alu_carry_reg;
    
    assign ex_alu_result   = alu_result_reg;
    assign ex_alu_overflow = alu_overflow_reg;
    assign ex_alu_carry    = alu_carry_reg;
    
    always @(*) begin
        alu_result_reg   = 32'h0;
        alu_overflow_reg = 1'b0;
        alu_carry_reg    = 1'b0;
        
        case (ex_alu_op)
            `ALU_ADD: begin
                alu_result_reg   = alu_sum;
                alu_overflow_reg = alu_ovf;
                alu_carry_reg    = alu_cout;
            end
            
            `ALU_SUB: begin
                alu_result_reg   = alu_diff;
                alu_overflow_reg = (ex_alu_operand_a[31] != ex_alu_operand_b[31]) && (alu_diff[31] != ex_alu_operand_a[31]);
                alu_carry_reg    = (ex_alu_operand_a >= ex_alu_operand_b);
            end
            
            `ALU_SLL: begin
                alu_result_reg = ex_alu_operand_a << alu_shamt;
            end
            
            `ALU_SLT: begin
                if (ex_alu_operand_a[31] != ex_alu_operand_b[31]) begin
                    alu_result_reg = {31'b0, ex_alu_operand_a[31]};
                end else begin
                    alu_result_reg = {31'b0, alu_diff[31]};
                end
            end
            
            `ALU_SLTU: begin
                alu_result_reg = {31'b0, (ex_alu_operand_a < ex_alu_operand_b)};
            end
            
            `ALU_XOR: begin
                alu_result_reg = ex_alu_operand_a ^ ex_alu_operand_b;
            end
            
            `ALU_SRL: begin
                alu_result_reg = ex_alu_operand_a >> alu_shamt;
            end
            
            `ALU_SRA: begin
                alu_result_reg = $signed(ex_alu_operand_a) >>> alu_shamt;
            end
            
            `ALU_OR: begin
                alu_result_reg = ex_alu_operand_a | ex_alu_operand_b;
            end
            
            `ALU_AND: begin
                alu_result_reg = ex_alu_operand_a & ex_alu_operand_b;
            end
            
            `ALU_PASS: begin
                alu_result_reg = ex_alu_operand_b;
            end
            
            default: begin
                alu_result_reg = 32'h0;
            end
        endcase
    end
    
    assign ex_alu_zero     = (ex_alu_result == 32'h0);
    assign ex_alu_negative = ex_alu_result[31];
    
    // ========================================================================
    // 11. BRANCH UNIT
    // ========================================================================
    wire signed [31:0] br_rs1_signed = ex_forward_rs1;
    wire signed [31:0] br_rs2_signed = ex_forward_rs2;
    
    reg br_condition;
    reg br_taken;
    reg [31:0] br_target;
    
    assign ex_branch_taken  = br_taken;
    assign ex_branch_target = br_target;
    
    // Evaluate branch condition
    always @(*) begin
        case (ex_funct3)
            `BR_BEQ:  br_condition = (ex_forward_rs1 == ex_forward_rs2);
            `BR_BNE:  br_condition = (ex_forward_rs1 != ex_forward_rs2);
            `BR_BLT:  br_condition = (br_rs1_signed < br_rs2_signed);
            `BR_BGE:  br_condition = (br_rs1_signed >= br_rs2_signed);
            `BR_BLTU: br_condition = (ex_forward_rs1 < ex_forward_rs2);
            `BR_BGEU: br_condition = (ex_forward_rs1 >= ex_forward_rs2);
            default:  br_condition = 1'b0;
        endcase
    end
    
    // Calculate branch/jump target
    always @(*) begin
        if (ex_jump) begin
            if (ex_is_jalr) begin
                br_target = (ex_forward_rs1 + ex_immediate) & 32'hFFFF_FFFE;
            end else begin
                br_target = ex_pc + ex_immediate;
            end
            br_taken = 1'b1;
        end else if (ex_branch && br_condition) begin
            br_target = ex_pc + ex_immediate;
            br_taken = 1'b1;
        end else begin
            br_target = ex_pc + 4;
            br_taken = 1'b0;
        end
    end
    
    // ========================================================================
    // 12. EX/MEM PIPELINE REGISTER
    // ========================================================================
    reg        exmem_reg_write, exmem_mem_read, exmem_mem_write;
    reg [1:0]  exmem_result_src;
    reg [2:0]  exmem_funct3;
    reg [31:0] exmem_alu_result, exmem_rs2_data;
    reg [4:0]  exmem_rd;
    reg [31:0] exmem_pc_plus_4;
    
    assign mem_reg_write  = exmem_reg_write;
    assign mem_mem_read   = exmem_mem_read;
    assign mem_mem_write  = exmem_mem_write;
    assign mem_result_src = exmem_result_src;
    assign mem_funct3     = exmem_funct3;
    assign mem_alu_result = exmem_alu_result;
    assign mem_rs2_data   = exmem_rs2_data;
    assign mem_rd         = exmem_rd;
    assign mem_pc_plus_4  = exmem_pc_plus_4;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            exmem_reg_write  <= 1'b0;
            exmem_mem_read   <= 1'b0;
            exmem_mem_write  <= 1'b0;
            exmem_result_src <= 2'b00;
            exmem_funct3     <= 3'b000;
            exmem_alu_result <= 32'h0;
            exmem_rs2_data   <= 32'h0;
            exmem_rd         <= 5'b0;
            exmem_pc_plus_4  <= 32'h0;
        end else if (!stall) begin
            exmem_reg_write  <= ex_reg_write;
            exmem_mem_read   <= ex_mem_read;
            exmem_mem_write  <= ex_mem_write;
            exmem_result_src <= ex_result_src;
            exmem_funct3     <= ex_funct3;
            exmem_alu_result <= ex_alu_result;
            exmem_rs2_data   <= ex_forward_rs2;
            exmem_rd         <= ex_rd;
            exmem_pc_plus_4  <= ex_pc_plus_4;
        end
    end
    
    // ========================================================================
    // 13. DATA MEMORY
    // ========================================================================
    // ── Word-wide DMEM (1024 x 32-bit) — inferred as Block RAM by Vivado ────
    parameter DMEM_WORDS = 1024;  // 4KB = 1024 x 32-bit words

    reg [31:0] dmem [0:DMEM_WORDS-1];
    // Word address: drop bottom 2 bits, mask to DMEM size
    wire [9:0]  dmem_word_addr_w = mem_alu_result[11:2];  // 10-bit word index
    // Byte-write enables from funct3 and byte offset
    wire [1:0]  dmem_byte_off    = mem_alu_result[1:0];
    reg  [3:0]  dmem_we;          // one bit per byte lane

    reg [31:0] dmem_read_data_reg;
    // Mux: peripheral read data overrides internal DMEM when accessing APB peripherals
    assign mem_read_data = peripheral_access ? mem_read_data_ext : dmem_read_data_reg;

    // ── Write-enable decode ───────────────────────────────────────────────────
    always @(*) begin
        dmem_we = 4'b0000;
        if (mem_mem_write) begin
            case (mem_funct3)
                `LS_BYTE: dmem_we = 4'b0001 << dmem_byte_off;
                `LS_HALF: dmem_we = 4'b0011 << dmem_byte_off;
                `LS_WORD: dmem_we = 4'b1111;
                default:  dmem_we = 4'b0000;
            endcase
        end
    end

    // ── Single-port synchronous write (one word, byte enables) ───────────────
    // Vivado infers this as Block RAM (true dual-port or simple-dual-port BRAM)
    always @(posedge clk) begin
        if (dmem_we[0]) dmem[dmem_word_addr_w][ 7: 0] <= mem_rs2_data[ 7: 0];
        if (dmem_we[1]) dmem[dmem_word_addr_w][15: 8] <= mem_rs2_data[15: 8];
        if (dmem_we[2]) dmem[dmem_word_addr_w][23:16] <= mem_rs2_data[23:16];
        if (dmem_we[3]) dmem[dmem_word_addr_w][31:24] <= mem_rs2_data[31:24];
    end

    // ── Synchronous read (registered — standard BRAM read mode) ─────────────
    reg [31:0] dmem_raw_word;
    always @(posedge clk) begin
        dmem_raw_word <= dmem[dmem_word_addr_w];
    end

    // ── Byte/half-word extract (combinational, after registered read) ─────────
    always @(*) begin
        dmem_read_data_reg = 32'h0;
        if (mem_mem_read) begin
            case (mem_funct3)
                `LS_BYTE: begin
                    case (dmem_byte_off)
                        2'b00: dmem_read_data_reg = {{24{dmem_raw_word[7]}}, dmem_raw_word[7:0]};
                        2'b01: dmem_read_data_reg = {{24{dmem_raw_word[15]}}, dmem_raw_word[15:8]};
                        2'b10: dmem_read_data_reg = {{24{dmem_raw_word[23]}}, dmem_raw_word[23:16]};
                        2'b11: dmem_read_data_reg = {{24{dmem_raw_word[31]}}, dmem_raw_word[31:24]};
                    endcase
                end
                `LS_HALF: begin
                    case (dmem_byte_off[1])
                        1'b0:  dmem_read_data_reg = {{16{dmem_raw_word[15]}}, dmem_raw_word[15:0]};
                        1'b1:  dmem_read_data_reg = {{16{dmem_raw_word[31]}}, dmem_raw_word[31:16]};
                    endcase
                end
                `LS_WORD:  dmem_read_data_reg = dmem_raw_word;
                `LS_BYTEU: begin
                    case (dmem_byte_off)
                        2'b00: dmem_read_data_reg = {24'h0, dmem_raw_word[7:0]};
                        2'b01: dmem_read_data_reg = {24'h0, dmem_raw_word[15:8]};
                        2'b10: dmem_read_data_reg = {24'h0, dmem_raw_word[23:16]};
                        2'b11: dmem_read_data_reg = {24'h0, dmem_raw_word[31:24]};
                    endcase
                end
                `LS_HALFU: begin
                    case (dmem_byte_off[1])
                        1'b0:  dmem_read_data_reg = {16'h0, dmem_raw_word[15:0]};
                        1'b1:  dmem_read_data_reg = {16'h0, dmem_raw_word[31:16]};
                    endcase
                end
                default:   dmem_read_data_reg = 32'h0;
            endcase
        end
    end
    
    // ========================================================================
    // 14. MEM/WB PIPELINE REGISTER
    // ========================================================================
    reg        memwb_reg_write;
    reg [1:0]  memwb_result_src;
    reg [31:0] memwb_alu_result, memwb_read_data;
    reg [4:0]  memwb_rd;
    reg [31:0] memwb_pc_plus_4;
    
    assign wb_reg_write  = memwb_reg_write;
    assign wb_result_src = memwb_result_src;
    assign wb_alu_result = memwb_alu_result;
    assign wb_read_data  = memwb_read_data;
    assign wb_rd         = memwb_rd;
    assign wb_pc_plus_4  = memwb_pc_plus_4;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            memwb_reg_write  <= 1'b0;
            memwb_result_src <= 2'b00;
            memwb_alu_result <= 32'h0;
            memwb_read_data  <= 32'h0;
            memwb_rd         <= 5'b0;
            memwb_pc_plus_4  <= 32'h0;
        end else if (!stall) begin
            memwb_reg_write  <= mem_reg_write;
            memwb_result_src <= mem_result_src;
            memwb_alu_result <= mem_alu_result;
            memwb_read_data  <= mem_read_data;
            memwb_rd         <= mem_rd;
            memwb_pc_plus_4  <= mem_pc_plus_4;
        end
    end

endmodule
