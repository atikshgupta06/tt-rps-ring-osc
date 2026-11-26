`default_nettype none

// Tiny Tapeout Rock-Paper-Scissors game with score counter
// ui_in[1:0]: P1 move, ui_in[3:2]: P2 move (00=Rock, 01=Paper, 10=Scissors, 11=Invalid)
// ui_in[4]: play button, ui_in[5]: clear scores
// uo_out[1:0]: last winner, uo_out[4:2]: P1 score, uo_out[7:5]: P2 score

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
    wire play = ui_in[4];
    wire clear = ui_in[5];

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

    // Hook up outputs and tie off unused pins
    assign uo_out = {p2_score, p1_score, last_res};
    assign uio_out = 8'b0;
    assign uio_oe = 8'b0;

    wire _unused = &{ena, ui_in[7:6], uio_in, 1'b0};

endmodule
