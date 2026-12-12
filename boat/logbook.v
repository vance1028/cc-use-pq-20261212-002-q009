// A query sees the latest committed set before the accepting edge.
// Replies own their copy, even if every slot is subsequently overwritten.
module logbook (
    input wire clk,
    input wire reset,
    input wire commit,
    input wire [255:0] record,
    input wire [383:0] detail,
    input wire [255:0] totals,
    input wire query_valid,
    output wire query_ready,
    input wire [1:0] selector,
    input wire [15:0] run_id,
    input wire [7:0] beat,
    input wire [2:0] age,
    input wire [1:0] page,
    input wire [1:0] seat,
    output reg result_valid,
    input wire result_ready,
    output reg found,
    output reg [255:0] result,
    output reg [23:0] result_key,
    output reg [3:0] retained,
    output reg [15:0] evictions
);
    localparam EXACT = 0;
    localparam RECENT = 1;
    localparam LAST_GOOD = 2;
    localparam LAST_FINAL = 3;
    localparam REPORT = 0;
    localparam SENSOR = 1;
    localparam SESSION = 2;
    localparam DIRECTORY = 3;

    reg [255:0] records [0:7];
    reg [383:0] sensors [0:7];
    reg [255:0] summaries [0:7];
    reg [2:0] cursor;
    reg [2:0] selected;
    reg matched;
    integer offset;
    reg [2:0] candidate;
    reg [255:0] item;
    reg match;
    reg [2:0] depth;
    reg [255:0] payload;
    reg [95:0] local_data;

    assign query_ready = !reset && (!result_valid || result_ready);

    always @* begin
        matched = 0;
        selected = 0;
        depth = 0;
        for (offset = 0; offset < 8; offset = offset + 1) begin
            candidate = cursor - 3'd1 - offset[2:0];
            item = records[candidate];
            case (selector)
                EXACT: match = item[23:0] == {beat,run_id};
                RECENT: match = age == offset[2:0];
                LAST_GOOD: match = item[15:0] == run_id && item[27];
                LAST_FINAL: match = item[15:0] == run_id && |item[31:29];
                default: match = 0;
            endcase
            if (offset < retained && match && !matched) begin
                selected = candidate;
                depth = offset[2:0];
                matched = 1;
            end
        end
    end

    always @* begin
        local_data = sensors[selected][seat*96 +: 96];
        payload = 0;
        if (matched) begin
            case (page)
                REPORT: payload = records[selected];
                SENSOR: begin
                    payload[95:0] = local_data;
                    payload[97:96] = seat;
                    payload[103:100] = records[selected][251:248];
                    payload[127:104] = records[selected][23:0];
                end
                SESSION: payload = summaries[selected];
                DIRECTORY: begin
                    payload[23:0] = records[selected][23:0];
                    payload[31:24] = records[selected][31:24];
                    payload[34:32] = depth;
                    payload[43:40] = retained;
                    payload[63:48] = evictions;
                    payload[87:64] = records[cursor - 3'd1][23:0];
                    payload[111:88] = records[cursor - retained[2:0]][23:0];
                end
            endcase
        end
    end

    always @(posedge clk) begin
        if (reset) begin
            cursor <= 0;
            retained <= 0;
            evictions <= 0;
        end else if (commit) begin
            records[cursor] <= record;
            sensors[cursor] <= detail;
            summaries[cursor] <= totals;
            cursor <= cursor + 1'b1;
            if (retained < 8)
                retained <= retained + 1'b1;
            else if (evictions != 16'hffff)
                evictions <= evictions + 1'b1;
        end
    end

    always @(posedge clk) begin
        if (reset) begin
            result_valid <= 0;
            found <= 0;
            result <= 0;
            result_key <= 0;
        end else if (query_ready) begin
            result_valid <= query_valid;
            if (query_valid) begin
                found <= matched;
                result <= payload;
                result_key <= matched ? records[selected][23:0] : 24'b0;
            end
        end
    end
endmodule
