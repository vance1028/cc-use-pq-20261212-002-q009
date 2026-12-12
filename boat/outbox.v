// Each record has two independent recipients. A free slot is announced
// only after both sides have accepted the oldest outstanding copy.
module outbox #(
    parameter WIDTH = 256,
    parameter ADDR = 2
) (
    input wire clk,
    input wire reset,
    input wire push,
    input wire [WIDTH-1:0] item,
    output wire space,
    output wire live_valid,
    input wire live_ready,
    output wire [WIDTH-1:0] live_data,
    output wire wire_valid,
    input wire wire_ready,
    output wire [WIDTH-1:0] wire_data,
    output wire [ADDR:0] live_count,
    output wire [ADDR:0] wire_count,
    output reg [ADDR:0] high_water,
    output reg [15:0] live_stalls,
    output reg [15:0] wire_stalls
);
    localparam DEPTH = 1 << ADDR;
    reg [WIDTH-1:0] slots [0:DEPTH-1];
    reg [ADDR:0] producer;
    reg [ADDR:0] display;
    reg [ADDR:0] recorder;
    assign live_count = producer - display;
    assign wire_count = producer - recorder;
    assign live_valid = !reset && live_count != 0;
    assign wire_valid = !reset && wire_count != 0;
    assign live_data = slots[display[ADDR-1:0]];
    assign wire_data = slots[recorder[ADDR-1:0]];
    wire advance_display = live_valid && live_ready;
    wire advance_recorder = wire_valid && wire_ready;
    assign space = !reset && live_count < DEPTH && wire_count < DEPTH;
    wire write = push && space;
    wire [ADDR:0] after_live = live_count + write - advance_display;
    wire [ADDR:0] after_wire = wire_count + write - advance_recorder;
    wire [ADDR:0] occupied = after_live > after_wire ? after_live : after_wire;

    always @(posedge clk) begin
        if (write)
            slots[producer[ADDR-1:0]] <= item;
    end

    always @(posedge clk) begin
        if (reset) begin
            producer <= 0;
            display <= 0;
            recorder <= 0;
            high_water <= 0;
            live_stalls <= 0;
            wire_stalls <= 0;
        end else begin
            if (write)
                producer <= producer + 1'b1;
            if (advance_display)
                display <= display + 1'b1;
            if (advance_recorder)
                recorder <= recorder + 1'b1;
            if (occupied > high_water)
                high_water <= occupied;
            if (live_valid && !live_ready && live_stalls != 16'hffff)
                live_stalls <= live_stalls + 1'b1;
            if (wire_valid && !wire_ready && wire_stalls != 16'hffff)
                wire_stalls <= wire_stalls + 1'b1;
        end
    end
endmodule
