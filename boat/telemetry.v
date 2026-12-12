// Byte stream for a recorder with a separate ready line.
// A5 5A, version, byte count, low byte first payload, CRC high then low.
module telemetry #(
    parameter WIDTH = 256
) (
    input wire clk,
    input wire reset,
    input wire valid,
    output wire ready,
    input wire [WIDTH-1:0] record,
    output wire tx_valid,
    input wire tx_ready,
    output reg [7:0] tx_data,
    output wire tx_last,
    output wire tx_first,
    output reg [15:0] sent
);
    localparam BYTES = WIDTH / 8;
    localparam SYNC = 0;
    localparam PREAMBLE = 1;
    localparam VERSION = 2;
    localparam LENGTH = 3;
    localparam BODY = 4;
    localparam CHECK_HI = 5;
    localparam CHECK_LO = 6;
    reg [2:0] state;
    reg [7:0] position;
    reg [15:0] crc;

    function [15:0] extend_crc;
        input [15:0] current;
        input [7:0] octet;
        reg [15:0] value;
        integer bit_no;
        begin
            value = current ^ {octet, 8'h00};
            for (bit_no = 0; bit_no < 8; bit_no = bit_no + 1) begin
                if (value[15])
                    value = (value << 1) ^ 16'h1021;
                else
                    value = value << 1;
            end
            extend_crc = value;
        end
    endfunction

    assign tx_valid = !reset && valid;
    assign tx_last = tx_valid && state == CHECK_LO;
    assign tx_first = tx_valid && state == SYNC;
    assign ready = tx_last && tx_ready;
    wire sent_byte = tx_valid && tx_ready;

    always @* begin
        case (state)
            SYNC: tx_data = 8'ha5;
            PREAMBLE: tx_data = 8'h5a;
            VERSION: tx_data = 8'h01;
            LENGTH: tx_data = BYTES;
            BODY: tx_data = record[position * 8 +: 8];
            CHECK_HI: tx_data = crc[15:8];
            CHECK_LO: tx_data = crc[7:0];
            default: tx_data = 0;
        endcase
    end

    always @(posedge clk) begin
        if (reset) begin
            crc <= 16'hffff;
            position <= 0;
            state <= SYNC;
            sent <= 0;
        end else if (sent_byte) begin
            case (state)
                SYNC: begin
                    crc <= 16'hffff;
                    state <= PREAMBLE;
                end
                PREAMBLE: state <= VERSION;
                VERSION: begin
                    crc <= extend_crc(crc, tx_data);
                    state <= LENGTH;
                end
                LENGTH: begin
                    crc <= extend_crc(crc, tx_data);
                    position <= 0;
                    state <= BODY;
                end
                BODY: begin
                    crc <= extend_crc(crc, tx_data);
                    if (position == BYTES - 1)
                        state <= CHECK_HI;
                    else
                        position <= position + 1'b1;
                end
                CHECK_HI: state <= CHECK_LO;
                CHECK_LO: begin
                    state <= SYNC;
                    if (sent != 16'hffff)
                        sent <= sent + 1'b1;
                end
                default: state <= SYNC;
            endcase
        end
    end
endmodule
