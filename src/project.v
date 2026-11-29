`default_nettype none

// Tiny Tapeout Rock-Paper-Scissors game with score counter + ring oscillator
// ui_in[1:0]: P1 move, ui_in[3:2]: P2 move (00=Rock, 01=Paper, 10=Scissors, 11=Invalid)
// ui_in[4]: play button, ui_in[5]: clear scores
// ui_in[6]: ring oscillator enable
// ui_in[7]: debounce enable for the play button (0 = off, 1 = on)
// uo_out[1:0]: last winner, uo_out[4:2]: P1 score, uo_out[7:5]: P2 score
// uio_in[1:0]: ring length select (00=15, 01=31, 10=51, 11=71 stages)
// uio_in[2]: test mode - counter runs from clk instead of the ring
// uio_out[7:3]: ring oscillator divided down by 2^24, 2^20, 2^16, 2^12, 2^8

module tt_um_atikshgupta06_rps (
    input wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input wire ena,
    input wire clk,
    input wire rst_n
);

    // Move codes
    localparam ROCK = 2'b00;
    localparam PAPER = 2'b01;
    localparam SCISSORS = 2'b10;

    // Result codes
    localparam NONE = 2'b00;
    localparam P1 = 2'b01;
    localparam P2 = 2'b10;
    localparam TIE = 2'b11;

    // Map inputs
    wire [1:0] p1 = ui_in[1:0];
    wire [1:0] p2 = ui_in[3:2];
    wire play_raw = ui_in[4];
    wire clear_raw = ui_in[5];
    wire osc_en = ui_in[6];
    wire db_en = ui_in[7];
    wire [1:0] ring_sel = uio_in[1:0];
    wire test_clk_sel = uio_in[2];

    // Two flip-flop synchronizers on the play and clear buttons
    reg play_s1, play_s2;
    reg clear_s1, clear;
    always @(posedge clk) begin
        if (!rst_n) begin
            play_s1 <= 1'b0;
            play_s2 <= 1'b0;
            clear_s1 <= 1'b0;
            clear <= 1'b0;
        end else begin
            play_s1 <= play_raw;
            play_s2 <= play_s1;
            clear_s1 <= clear_raw;
            clear <= clear_s1;
        end
    end

    // Optional debounce: play only changes after staying the same for 2^18 clocks
    // (about 5 ms at 50 MHz)
    reg play_db;
    reg [17:0] db_count;
    always @(posedge clk) begin
        if (!rst_n) begin
            play_db <= 1'b0;
            db_count <= 18'd0;
        end else if (play_s2 == play_db) begin
            db_count <= 18'd0;
        end else if (db_count == 18'h3FFFF) begin
            play_db <= play_s2;
            db_count <= 18'd0;
        end else begin
            db_count <= db_count + 1'b1;
        end
    end

    wire play = db_en ? play_db : play_s2;

    // Check who wins the current round
    wire valid = (p1 != 2'b11) && (p2 != 2'b11);
    reg [1:0] winner;

    always @(*) begin
        if (!valid) begin
            winner = NONE;
        end else if (p1 == p2) begin
            winner = TIE;
        end else begin
            case ({p1, p2})
                {ROCK, SCISSORS},
                {PAPER, ROCK},
                {SCISSORS, PAPER}: winner = P1;
                default: winner = P2;
            endcase
        end
    end

    // Registers for edge detection, scores, and last result
    reg play_last;
    reg [1:0] last_res;
    reg [2:0] p1_score;
    reg [2:0] p2_score;

    wire play_edge = play && !play_last;

    always @(posedge clk) begin
        if (!rst_n) begin
            play_last <= 1'b0;
            last_res <= NONE;
            p1_score <= 3'd0;
            p2_score <= 3'd0;
        end else begin
            play_last <= play;

            if (clear) begin
                last_res <= NONE;
                p1_score <= 3'd0;
                p2_score <= 3'd0;
            end else if (play_edge) begin
                last_res <= winner;
                // Increment winner score, max out at 7
                if (winner == P1 && p1_score < 3'd7)
                    p1_score <= p1_score + 1'b1;
                if (winner == P2 && p2_score < 3'd7)
                    p2_score <= p2_score + 1'b1;
            end
        end
    end

    // Ring oscillator with selectable length, and divider
    wire osc;
    atikshgupta06_ring ring (
        .enable(osc_en),
        .sel(ring_sel),
        .out(osc)
    );

    // Test mode: clock the divider from clk so it can be checked in simulation
    wire div_clk;
    atikshgupta06_mux2 clk_select (
        .a(osc),
        .b(clk),
        .s(test_clk_sel),
        .y(div_clk)
    );

    wire [23:0] div;
    atikshgupta06_ripple div_chain (
        .clk_in(div_clk),
        .rst_n(rst_n),
        .count(div)
    );

    // Hook up outputs and tie off unused pins
    assign uo_out = {p2_score, p1_score, last_res};
    assign uio_out = {div[23], div[19], div[15], div[11], div[7], 3'b000};
    assign uio_oe = 8'b1111_1000;  // uio[2:0] are inputs, uio[7:3] are outputs

    wire _unused = &{ena, uio_in[7:3], 1'b0};

endmodule


// One inverter, kept as its own block so synthesis can't remove the ring
(* keep_hierarchy *)
module atikshgupta06_inv (
    input wire a,
    output wire y
);
    assign y = ~a;
endmodule


// NAND gate that starts and stops the ring
(* keep_hierarchy *)
module atikshgupta06_nand (
    input wire a,
    input wire b,
    output wire y
);
    assign y = ~(a & b);
endmodule


// 4-to-1 mux, kept as its own block like the gates
(* keep_hierarchy *)
module atikshgupta06_mux4 (
    input wire [3:0] d,
    input wire [1:0] s,
    output wire y
);
    assign y = d[s];
endmodule


// 2-to-1 mux used to pick the divider clock
(* keep_hierarchy *)
module atikshgupta06_mux2 (
    input wire a,
    input wire b,
    input wire s,
    output wire y
);
    assign y = s ? b : a;
endmodule


// Ring oscillator: 1 NAND + a chain of 70 inverters.
// The loop is closed from one of four taps, giving 15, 31, 51 or 71
// inverting stages (always odd, so it always oscillates).
// Measuring all four lengths separates the delay of one inverter
// from the fixed delay of the NAND, mux and wiring.
// When enable is low the NAND output sits high and the ring stops.
module atikshgupta06_ring (
    input wire enable,
    input wire [1:0] sel,
    output wire out
);
    localparam N = 70;
    wire [N:0] node;
    wire feedback;

    atikshgupta06_nand start (
        .a(enable),
        .b(feedback),
        .y(node[0])
    );

    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin : stage
            atikshgupta06_inv inv (
                .a(node[i]),
                .y(node[i+1])
            );
        end
    endgenerate

    // node[14] = 15 stages, node[30] = 31, node[50] = 51, node[70] = 71
    atikshgupta06_mux4 length_select (
        .d({node[70], node[50], node[30], node[14]}),
        .s(sel),
        .y(feedback)
    );

    assign out = feedback;
endmodule


// Ripple counter: each bit toggles when the bit before it falls,
// so bit k is the oscillator frequency divided by 2^(k+1)
module atikshgupta06_ripple (
    input wire clk_in,
    input wire rst_n,
    output wire [23:0] count
);
    wire [24:0] clk_chain;
    assign clk_chain[0] = clk_in;

    genvar i;
    generate
        for (i = 0; i < 24; i = i + 1) begin : bits
            atikshgupta06_tff tff (
                .clk(clk_chain[i]),
                .rst_n(rst_n),
                .q(count[i])
            );
            assign clk_chain[i+1] = count[i];
        end
    endgenerate
endmodule


// Toggle flip-flop: flips on every falling edge of clk
module atikshgupta06_tff (
    input wire clk,
    input wire rst_n,
    output reg q
);
    always @(negedge clk or negedge rst_n) begin
        if (!rst_n) q <= 1'b0;
        else q <= ~q;
    end
endmodule
