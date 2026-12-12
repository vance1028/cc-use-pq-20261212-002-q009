// One local sensor. The first excursion is retained even on a bad window.
module oar (
    input wire clk,
    input wire reset,
    input wire clear,
    input wire taking,
    input wire [7:0] index,
    input wire [7:0] sample,
    input wire present,
    input wire [7:0] attack,
    input wire [7:0] release_level,
    input wire [7:0] min_width,
    input wire [15:0] min_area,
    output wire eligible,
    output reg [7:0] peak_at,
    output reg [7:0] peak,
    output reg [15:0] area,
    output reg [7:0] first,
    output reg [7:0] last,
    output reg [7:0] width,
    output reg [7:0] missing,
    output wire [7:0] faults,
    output reg [7:0] first_gap,
    output reg [7:0] strokes,
    output reg [15:0] excess,
    output wire wet
);
    localparam WAITING = 0;
    localparam PULL = 1;
    localparam RECOVERED = 2;
    localparam REPEAT = 3;

    reg [1:0] phase;
    wire enter = sample >= attack;
    wire leave = sample <= release_level;
    wire no_stroke = strokes == 0;
    wire partial = phase == PULL || phase == REPEAT;
    wire too_short = !no_stroke && width < min_width;
    wire too_light = !no_stroke && area < min_area;
    // The lamp driver samples this at the same edge as the sensor.
    assign wet = taking && present && (partial ? !leave : enter);
    assign faults = {
        2'b00,
        strokes > 1,
        partial,
        too_light,
        too_short,
        no_stroke,
        missing != 0
    };
    assign eligible = faults == 0;

    always @(posedge clk) begin
        if (reset || clear) begin
            missing <= 0;
            first_gap <= 8'hff;
        end else if (taking && !present) begin
            if (missing == 0)
                first_gap <= index;
            missing <= missing + 1'b1;
        end
    end

    always @(posedge clk) begin
        if (reset || clear) begin
            phase <= WAITING;
            strokes <= 0;
            width <= 0;
            first <= 8'hff;
            last <= 8'hff;
            peak <= 0;
            peak_at <= 8'hff;
            area <= 0;
            excess <= 0;
        end else if (taking && present) begin
            case (phase)
                WAITING: begin
                    if (enter) begin
                        first <= index;
                        peak <= sample;
                        peak_at <= index;
                        width <= 1;
                        area <= {8'd0, sample};
                        phase <= PULL;
                        strokes <= 1;
                    end
                end
                PULL: begin
                    if (leave) begin
                        last <= index;
                        phase <= RECOVERED;
                    end else begin
                        width <= width + 1'b1;
                        area <= area + {8'd0, sample};
                        if (sample > peak) begin
                            peak <= sample;
                            peak_at <= index;
                        end
                    end
                end
                RECOVERED: begin
                    if (enter) begin
                        phase <= REPEAT;
                        strokes <= strokes + 1'b1;
                        excess <= excess + {8'd0, sample};
                    end
                end
                REPEAT: begin
                    if (leave)
                        phase <= RECOVERED;
                    else
                        excess <= excess + {8'd0, sample};
                end
            endcase
        end
    end
endmodule
