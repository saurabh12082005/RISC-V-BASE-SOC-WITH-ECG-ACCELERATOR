// ============================================================================
// ECG Accelerator with Pan-Tompkins Algorithm
// ============================================================================
// Features:
//   - XADC interface for analog sampling
//   - Derivative, Squaring, and Moving Average Filter (MAF)
//   - Peak detection for R-wave (Heart Rate calculation)
//   - APB Slave interface for CPU communication
// ============================================================================

`include "soc_defines.vh"

module ecg_accelerator_apb (
    input  wire        clk,
    input  wire        rst_n,
    
    // APB interface
    input  wire        apb_psel,
    input  wire        apb_penable,
    input  wire        apb_pwrite,
    input  wire [31:0] apb_paddr,
    input  wire [31:0] apb_pwdata,
    output reg  [31:0] apb_prdata,
    output wire        apb_pready,
    output wire        apb_pslverr,
    
    // Analog input (passed from top level)
    input  wire        v_p,
    input  wire        v_n
);

    // APB Slave signals
    assign apb_pready  = 1'b1;
    assign apb_pslverr = 1'b0;
    
    integer i;

    // ========================================================================
    // 1. XADC Interface (Analog Sampling)
    // ========================================================================
    wire [11:0] raw_sample;
    wire        sample_valid;
    
    xadc_interface xadc_inst (
        .clk(clk),
        .rst_n(rst_n),
        .v_p(v_p),
        .v_n(v_n),
        .sample_out(raw_sample),
        .valid_out(sample_valid)
    );

    // ========================================================================
    // 2. Pan-Tompkins Logic
    // ========================================================================
    
    // --- Step A: Derivative ---
    // y[n] = (1/8) [ 2x[n] + x[n-1] - x[n-3] - 2x[n-4] ]
    reg [11:0] d_buf [0:4];
    reg signed [15:0] derivative;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            derivative <= 16'd0;
            for (i=0; i<5; i=i+1) d_buf[i] <= 12'd0;
        end else if (sample_valid) begin
            d_buf[0] <= raw_sample;
            d_buf[1] <= d_buf[0];
            d_buf[2] <= d_buf[1];
            d_buf[3] <= d_buf[2];
            d_buf[4] <= d_buf[3];
            
            derivative <= ( (d_buf[0] << 1) + d_buf[1] - d_buf[3] - (d_buf[4] << 1) ) >>> 3;
        end
    end

    // --- Step B: Squaring ---
    reg [31:0] squared;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) squared <= 32'd0;
        else if (sample_valid) squared <= derivative * derivative;
    end

    // --- Step C: Moving Average Filter (MAF) ---
    parameter MAF_WINDOW = 32;
    reg [31:0] maf_buf [0:MAF_WINDOW-1];
    reg [31:0] maf_sum;
    wire [31:0] maf_out = maf_sum >> 5; // Divide by 32
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            maf_sum <= 32'd0;
            for (i=0; i<MAF_WINDOW; i=i+1) maf_buf[i] <= 32'd0;
        end else if (sample_valid) begin
            maf_sum <= maf_sum - maf_buf[MAF_WINDOW-1] + squared;
            maf_buf[0] <= squared;
            for (i=1; i<MAF_WINDOW; i=i+1) maf_buf[i] <= maf_buf[i-1];
        end
    end

    // --- Step D: Peak Detection & Heart Rate ---
    reg [31:0] threshold;
    reg [31:0] bpm;
    reg [31:0] beat_count;
    reg [31:0] timer_ticks;
    reg        last_state;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            threshold   <= 32'h0000_1000; // Default threshold
            bpm         <= 32'd0;
            beat_count  <= 32'd0;
            timer_ticks <= 32'd0;
            last_state  <= 1'b0;
        end else begin
            // APB Write to threshold
            if (apb_psel && apb_penable && apb_pwrite && (apb_paddr[7:0] == `ECG_THRESHOLD)) begin
                threshold <= apb_pwdata;
            end
            
            // Peak Detection
            if (sample_valid) begin
                if (maf_out > threshold && !last_state) begin
                    // Peak (R-wave) detected
                    beat_count <= beat_count + 1;
                    last_state <= 1'b1;
                    
                    // Simple BPM calc: 60 sec / (ticks * clock_period)
                    // For simulation/stub, we just increment beat_count
                end else if (maf_out < (threshold >> 1)) begin
                    last_state <= 1'b0;
                end
            end
        end
    end

    // Data-ready synchronization
    reg raw_data_ready;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            raw_data_ready <= 1'b0;
        end else begin
            if (sample_valid) begin
                raw_data_ready <= 1'b1;
            end else if (apb_psel && apb_penable && !apb_pwrite && (apb_paddr[7:0] == `ECG_DATA_RAW)) begin
                raw_data_ready <= 1'b0;
            end
        end
    end

    // ========================================================================
    // 3. APB Read Interface
    // ========================================================================
    always @(*) begin
        case (apb_paddr[7:0])
            `ECG_DATA_RAW:  apb_prdata = {16'h0, raw_data_ready, 3'h0, raw_sample};
            `ECG_DATA_FILT: apb_prdata = maf_out;
            `ECG_BPM:       apb_prdata = beat_count; // Number of peaks detected
            `ECG_THRESHOLD: apb_prdata = threshold;
            default:        apb_prdata = 32'h0;
        endcase
    end

endmodule

// ----------------------------------------------------------------------------
// XADC Interface Wrapper
// ----------------------------------------------------------------------------
module xadc_interface (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        v_p,
    input  wire        v_n,
    output reg  [11:0] sample_out,
    output reg         valid_out
);

`ifdef SIMULATION
    // Simulation Model: Sine wave + noise
    reg [15:0] phase;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            phase      <= 16'd0;
            sample_out <= 12'd0;
            valid_out  <= 1'b0;
        end else begin
            phase      <= phase + 1;
            valid_out  <= (phase[7:0] == 8'hFF); // Sample every 256 cycles
            if (valid_out) begin
                // Fake ECG-like pulse: large spike at phase[15:12] == 0
                if (phase[15:12] == 4'h0)
                    sample_out <= 12'hFFF; 
                else
                    sample_out <= 12'h200 + phase[11:4]; // Baseline + noise
            end
        end
    end
`else
    // Xilinx XADC Instantiation
    wire [15:0] do_out;
    wire        drdy_out;
    
    XADC #(
        .INIT_40(16'h1000), // Averaging/settling
        .INIT_41(16'h21AF), // Continuous sampling, bipolar
        .INIT_42(16'h0400), // Clock div
        .INIT_48(16'h0800), // Sequence (VP/VN)
        .SIM_DEVICE("7SERIES")
    ) xadc_core (
        .DADDR(7'h16),     // JXADC Pin 1/7 (VAUX6)
        .DCLK(clk),
        .DEN(1'b1),
        .DI(16'h0),
        .DWE(1'b0),
        .DO(do_out),
        .DRDY(drdy_out),
        .RESET(!rst_n),
        .VP(1'b0),
        .VN(1'b0),
        .VAUXP({9'h0, v_p, 6'h0}), // Auxiliary Channel 6
        .VAUXN({9'h0, v_n, 6'h0}),
        .CONVST(1'b0)
    );
    
    always @(posedge clk) begin
        valid_out  <= drdy_out;
        sample_out <= do_out[15:4]; // 12-bit result
    end
`endif

endmodule
