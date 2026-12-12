// Command ownership and sampling windows. A reservation is made before
// exposing sample_ready. Nothing else can emit until this window closes.
module helm (
    input wire clk,
    input wire reset,
    input wire cmd_valid,
    input wire [2:0] cmd,
    input wire [127:0] settings,
    output wire cmd_ready,
    output reg reply_valid,
    input wire reply_ready,
    output reg [3:0] reply_code,
    input wire space,
    input wire final_result,
    output wire start_session,
    output wire begin_beat,
    output wire taking,
    output wire ending,
    output wire publish,
    output reg aborted,
    output reg manual,
    output reg [7:0] index,
    output reg [7:0] beat,
    output reg [127:0] active,
    output reg [2:0] state,
    output reg [15:0] refused,
    output reg [15:0] waits
);
    localparam IDLE = 0;
    localparam ARMED = 1;
    localparam RECORD = 2;
    localparam SCORE = 3;
    localparam PAUSED = 4;
    localparam DONE = 5;

    localparam OPEN = 0;
    localparam DRUM = 1;
    localparam CANCEL = 2;
    localparam PAUSE = 3;
    localparam RESUME = 4;
    localparam CLOSE = 5;

    localparam OK = 0;
    localparam BAD_STATE = 1;
    localparam BAD_LEVEL = 2;
    localparam BAD_WINDOW = 3;
    localparam BAD_ROUTE = 4;
    localparam OLD_RUN = 5;
    localparam RESERVED = 6;
    localparam UNKNOWN = 7;

    wire [15:0] run_number = settings[15:0];
    wire [7:0] duration = settings[23:16];
    wire [7:0] attack = settings[31:24];
    wire [7:0] release_level = settings[39:32];
    wire [7:0] minimum = settings[47:40];
    wire [15:0] area_limit = settings[63:48];
    wire [7:0] phase_limit = settings[71:64];
    wire [23:0] target = settings[111:88];
    wire [7:0] max_beats = settings[119:112];
    wire [15:0] possible_area = (duration - 8'd1) * 8'd255;
    wire can_open = state == IDLE || state == DONE;
    wire between = state == ARMED || state == PAUSED;
    wire needs_slot = (state == ARMED && cmd == DRUM) ||
                      (between && cmd == CLOSE);
    wire reply_slot = !reply_valid || reply_ready;
    wire waiting = cmd_valid && reply_slot && needs_slot && !space;
    reg [3:0] decision;

    always @* begin
        decision = OK;
        case (cmd)
            OPEN: begin
                if (!can_open)
                    decision = BAD_STATE;
                else if (settings[127:120] != 0)
                    decision = RESERVED;
                else if (run_number == 0 || run_number <= active[15:0])
                    decision = OLD_RUN;
                else if (attack == 0 || release_level >= attack)
                    decision = BAD_LEVEL;
                else if (duration < 3 || minimum == 0 || minimum >= duration)
                    decision = BAD_WINDOW;
                else if (area_limit == 0 || area_limit > possible_area ||
                         phase_limit >= duration)
                    decision = BAD_WINDOW;
                else if (target == 0 || max_beats == 0)
                    decision = BAD_ROUTE;
            end
            DRUM: if (state != ARMED) decision = BAD_STATE;
            CANCEL: if (state != RECORD) decision = BAD_STATE;
            PAUSE: if (state != ARMED) decision = BAD_STATE;
            RESUME: if (state != PAUSED) decision = BAD_STATE;
            CLOSE: if (!between) decision = BAD_STATE;
            default: decision = UNKNOWN;
        endcase
    end

    assign cmd_ready = !reset && reply_slot && (!needs_slot || space);
    wire transfer = cmd_valid && cmd_ready;
    wire accepted = transfer && decision == OK;
    assign start_session = accepted && cmd == OPEN;
    assign begin_beat = accepted && cmd == DRUM;
    assign ending = accepted && cmd == CLOSE;
    wire cancel_now = accepted && cmd == CANCEL;
    assign taking = !reset && state == RECORD && !cancel_now;
    assign publish = !reset && state == SCORE && space;

    always @(posedge clk) begin
        if (reset) begin
            reply_valid <= 0;
            reply_code <= OK;
            waits <= 0;
            refused <= 0;
        end else begin
            if (reply_slot)
                reply_valid <= cmd_valid && cmd_ready;
            if (transfer) begin
                reply_code <= decision;
                if (decision != OK && refused != 16'hffff)
                    refused <= refused + 1'b1;
            end
            if (waiting && waits != 16'hffff)
                waits <= waits + 1'b1;
        end
    end

    always @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            index <= 0;
            beat <= 0;
            active <= 0;
            manual <= 0;
            aborted <= 0;
        end else begin
            case (state)
                IDLE, DONE: begin
                    if (start_session) begin
                        active <= settings;
                        state <= ARMED;
                        index <= 0;
                        beat <= 0;
                        manual <= 0;
                        aborted <= 0;
                    end
                end
                ARMED, PAUSED: begin
                    if (begin_beat || ending) begin
                        index <= 0;
                        beat <= beat + 1'b1;
                        aborted <= 0;
                        manual <= ending;
                        state <= ending ? SCORE : RECORD;
                    end else if (accepted && cmd == PAUSE) begin
                        state <= PAUSED;
                    end else if (accepted && cmd == RESUME) begin
                        state <= ARMED;
                    end
                end
                RECORD: begin
                    if (cancel_now) begin
                        aborted <= 1;
                        state <= SCORE;
                    end else if (index == active[23:16] - 1'b1) begin
                        state <= SCORE;
                    end else begin
                        index <= index + 1'b1;
                    end
                end
                SCORE: begin
                    if (publish)
                        state <= final_result ? DONE : ARMED;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
