`timescale 1ns/1ps
module regatta;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset = 1;
    reg cmd_valid = 0;
    reg [2:0] cmd = 0;
    reg [127:0] settings = 0;
    reg reply_ready = 1;
    reg [31:0] samples = 0;
    reg [3:0] present = 15;
    reg live_ready = 1;
    reg tx_ready = 1;
    reg query_valid = 0;
    reg [1:0] selector = 0;
    reg [15:0] run_id = 1;
    reg [7:0] query_beat = 1;
    reg [2:0] age = 0;
    reg [1:0] page = 0;
    reg [1:0] seat = 0;
    reg result_ready = 1;
    reg coach_tick = 0;
    reg scan_tick = 1;
    wire cmd_ready, reply_valid, taking, committed;
    wire [3:0] reply_code;
    wire [7:0] index, beat;
    wire [2:0] state;
    wire [23:0] distance;
    wire [255:0] report, live_data, result;
    wire live_valid, tx_valid, tx_first, tx_last;
    wire [7:0] tx_data;
    wire query_ready, result_valid, found;
    wire [23:0] result_key, visible_key;
    wire [3:0] ease, press, check_seat, move_earlier, move_later;
    wire [3:0] contact, cue_latched, ticks_left, observed;
    wire [1:0] finish_light;
    wire best_light, cue_active, visible, frame_start;
    wire [127:0] health;
    wire [2:0] panel_row;
    wire [15:0] panel_columns, skipped;
    wire [9:0] progress;
    wire [15:0] seat_errors, early_count, late_count, ease_count, corrections;
    trainer dut (.*);

    integer commits = 0;
    integer displays = 0;
    integer frames = 0;
    integer octet = 0;
    integer cycles = 0;
    reg [255:0] expected [0:255];
    reg [255:0] received;
    reg [15:0] checksum;
    reg [7:0] held_octet;
    reg held_last;
    reg hold_byte = 0;
    reg hold_live = 0;
    reg [255:0] held_record;
    reg [23:0] prior_view;
    reg seen_view = 0;

    function [15:0] crc;
        input [15:0] initial_crc;
        input [7:0] data;
        integer k;
        reg feedback;
        begin
            crc = initial_crc;
            for (k = 7; k >= 0; k = k - 1) begin
                feedback = crc[15] ^ data[k];
                crc = {crc[14:0], 1'b0};
                if (feedback)
                    crc = crc ^ 16'h1021;
            end
        end
    endfunction

    always @(posedge clk) begin
        cycles = cycles + 1;
        if (cycles > 30000)
            $fatal(1, "timeout");
        if (reset) begin
            commits = 0;
            displays = 0;
            frames = 0;
            octet = 0;
            hold_byte = 0;
            hold_live = 0;
            seen_view = 0;
        end else begin
            if (committed) begin
                if (^report === 1'bx) $fatal(1, "unknown report");
                expected[commits] = report;
                commits = commits + 1;
                $display("BEAT run=%0d id=%0d flags=%h advance=%0d distance=%0d cue=%0d skew=%0d bias=%0d valid=%h streak=%0d",
                    report[15:0], beat, report[31:24], report[73:56],
                    report[55:32], report[77:74], report[103:96],
                    report[154:138], report[251:248], report[87:80]);
            end
            if (hold_live && (!live_valid || live_data !== held_record))
                $fatal(1, "display changed while paused");
            hold_live = live_valid && !live_ready;
            held_record = live_data;
            if (live_valid && live_ready) begin
                if (displays >= commits || live_data !== expected[displays])
                    $fatal(1, "display order");
                displays = displays + 1;
            end
            if (hold_byte && (!tx_valid || held_octet !== tx_data || held_last !== tx_last))
                $fatal(1, "recorder changed while paused");
            hold_byte = tx_valid && !tx_ready;
            held_octet = tx_data;
            held_last = tx_last;
            if (tx_valid && tx_ready) begin
                if (tx_first !== (octet == 0) || tx_last !== (octet == 37))
                    $fatal(1, "frame flags");
                case (octet)
                    0: begin
                        if (tx_data !== 8'ha5) $fatal(1, "sync");
                        checksum = 16'hffff;
                    end
                    1: if (tx_data !== 8'h5a) $fatal(1, "preamble");
                    2: if (tx_data !== 1) $fatal(1, "version");
                    3: if (tx_data !== 32) $fatal(1, "length");
                    36: if (tx_data !== checksum[15:8]) $fatal(1, "crc high");
                    37: begin
                        if (tx_data !== checksum[7:0]) $fatal(1, "crc low");
                        if (frames >= commits || received !== expected[frames])
                            $fatal(1, "recorder order");
                        frames = frames + 1;
                    end
                    default: received[(octet-4)*8 +: 8] = tx_data;
                endcase
                if (octet >= 2 && octet < 36)
                    checksum = crc(checksum, tx_data);
                octet = octet == 37 ? 0 : octet + 1;
            end
            if (seen_view && panel_row != 0 && visible_key !== prior_view)
                $fatal(1, "mixed panel");
            seen_view = visible;
            prior_view = visible_key;
        end
    end

    task step;
        begin
            @(posedge clk);
            @(negedge clk);
        end
    endtask

    task command;
        input [2:0] op;
        input [3:0] expect_code;
        begin
            cmd = op;
            cmd_valid = 1;
            #1;
            while (!cmd_ready) step;
            step;
            cmd_valid = 0;
            if (!reply_valid || reply_code !== expect_code)
                $fatal(1, "command %d gave %d wanted %d",op,reply_code,expect_code);
        end
    endtask

    task restart;
        begin
            reset = 1;
            cmd_valid = 0;
            query_valid = 0;
            reply_ready = 1;
            live_ready = 1;
            tx_ready = 1;
            result_ready = 1;
            coach_tick = 0;
            scan_tick = 1;
            samples = 0;
            present = 15;
            repeat (2) step;
            reset = 0;
            #1;
            if (state !== 0 || live_valid || tx_valid || result_valid || distance !== 0)
                $fatal(1, "reset");
        end
    endtask

    task configure;
        input [15:0] number;
        input [23:0] goal;
        input [7:0] max_beats;
        begin
            settings = 0;
            settings[15:0] = number;
            settings[23:16] = 8;
            settings[31:24] = 40;
            settings[39:32] = 10;
            settings[47:40] = 2;
            settings[63:48] = 90;
            settings[71:64] = 1;
            settings[87:72] = 20;
            settings[111:88] = goal;
            settings[119:112] = max_beats;
        end
    endtask

    task settle;
        begin
            tx_ready = 1;
            live_ready = 1;
            while (displays != commits || frames != commits) step;
            step;
            if (health[5:0] !== 0 || health[95:80] !== frames)
                $fatal(1, "delivery incomplete");
        end
    endtask

    task query;
        input [1:0] method;
        input [1:0] kind;
        input [7:0] number;
        input hit;
        begin
            selector = method;
            page = kind;
            query_beat = number;
            query_valid = 1;
            #1;
            if (!query_ready) $fatal(1, "query stalled");
            step;
            query_valid = 0;
            if (!result_valid || found !== hit)
                $fatal(1, "unexpected lookup %d %d", number, found);
            if (!hit && (result !== 0 || result_key !== 0))
                $fatal(1, "stale lookup");
        end
    endtask

    function [7:0] force_at;
        input integer variant;
        input integer pos;
        input integer lane;
        integer x;
        begin
            x = pos;
            if (lane == 3 && variant == 1) x = pos - 1;
            if (lane == 3 && variant == 2) x = pos - 2;
            if (variant == 9) x = pos - 4;
            force_at = 0;
            if (x == 1) force_at = 40;
            if (x == 2) force_at = 60;
            if (x == 3) force_at = 10;
            if (variant == 3 && lane == 0 && pos == 2) force_at = 80;
            if (variant == 4 && lane == 0 && pos == 2) force_at = 81;
            if (variant == 5 && lane == 1 && pos == 2) force_at = 120;
            if (variant == 7 && lane == 2 && pos == 5) force_at = 48;
            if (variant == 8 && lane == 1 && pos >= 3) force_at = 12;
            if (variant == 10 && lane == 1 && pos == 2) force_at = 48;
            if (variant == 11 && lane == 0) force_at = 0;
            if (variant == 12 && pos == 1) force_at = 60;
        end
    endfunction

    task stroke;
        input integer variant;
        integer t, n;
        begin
            command(1,0);
            for (t = 0; t < 8; t = t + 1) begin
                if (!taking || index !== t) $fatal(1, "sample window");
                present = (variant == 6 && t == 2) ? 4'b1110 : 15;
                for (n = 0; n < 4; n = n + 1)
                    samples[n*8 +: 8] = force_at(variant,t,n);
                step;
            end
            samples = 0;
            present = 15;
            if (!committed || taking) $fatal(1, "end of beat");
            step;
            case (variant)
                0,1,3,9,12: if (cue_latched !== 0) $fatal(1, "good beat rejected");
                2: if (move_earlier !== 8 || move_later !== 7) $fatal(1, "timing cue");
                4: if (ease !== 5 || press !== 10) $fatal(1, "port cue");
                5: if (ease !== 10 || press !== 5) $fatal(1, "starboard cue");
                6,11: if (check_seat !== 1) $fatal(1, "seat zero");
                7: if (check_seat !== 4) $fatal(1, "repeated entry");
                8,10: if (check_seat !== 2) $fatal(1, "weak or incomplete");
            endcase
        end
    endtask

    task exercise;
        input integer scenario;
        integer k;
        reg [255:0] saved;
        begin
            restart;
            configure(1, 5000, 20);
            if (scenario == 13) configure(1, 750, 2);
            if (scenario == 14) configure(1, 801, 2);
            command(0,0);
            run_id = 1;
            seat = 0;
            age = 0;
            case (scenario)
                0,1,2,3,4,5,6,7,8,9,10,11,12: begin
                    stroke(scenario);
                    query(0,1,1,1);
                    $display("SENSOR area=%0d peak_at=%0d first=%0d release=%0d missing=%0d",
                        result[15:0],result[23:16],result[39:32],result[47:40],result[63:56]);
                    if (scenario == 6 && (result[63:56] !== 1 || result[71:64] !== 2))
                        $fatal(1, "missing evidence");
                    if (scenario == 12 && result[23:16] !== 1)
                        $fatal(1, "first maximum");
                    if (scenario == 9 && result[47:40] !== 7)
                        $fatal(1, "last release");
                end
                13,14: begin
                    stroke(0);
                    stroke(1);
                    if (state !== 5) $fatal(1, "last attempt");
                    if (scenario == 13 && (distance !== 750 || finish_light !== 1))
                        $fatal(1, "goal priority");
                    if (scenario == 14 && (distance !== 800 || finish_light !== 2))
                        $fatal(1, "expired");
                    query(3,2,0,1);
                    if (result[156:131] !== 800) $fatal(1, "raw total");
                    if (result[180:157] !== distance) $fatal(1, "capped total");
                    if (result[112:105] !== 1) $fatal(1, "strongest tie");
                end
                15: begin
                    stroke(0);
                    command(1,0);
                    repeat (7) step;
                    if (!taking || index !== 7) $fatal(1, "cancel edge");
                    command(2,0);
                    if (!committed || !report[28] || report[87:80] !== 0)
                        $fatal(1, "cancellation");
                    step;
                    command(3,0);
                    command(1,1);
                    command(4,0);
                    stroke(0);
                    if (distance !== 800 || observed !== 2) $fatal(1, "cancel count");
                end
                16: begin
                    live_ready = 0;
                    tx_ready = 0;
                    repeat (4) stroke(0);
                    live_ready = 1;
                    repeat (6) step;
                    if (displays !== 4 || frames !== 0) $fatal(1, "separate reads");
                    cmd = 1;
                    cmd_valid = 1;
                    repeat (5) begin
                        step;
                        if (cmd_ready || taking) $fatal(1, "lost reservation");
                    end
                    tx_ready = 1;
                    while (!cmd_ready) step;
                    step;
                    cmd_valid = 0;
                    if (!taking) $fatal(1, "resume");
                    command(2,0);
                    step;
                    if (health[47:32] < 5) $fatal(1, "wait diagnostic");
                end
                17: begin
                    stroke(0);
                    query(0,0,1,1);
                    saved = result;
                    result_ready = 0;
                    repeat (9) stroke(2);
                    if (query_ready || result !== saved) $fatal(1, "held report");
                    if (observed !== 8 || late_count !== 16'h8000)
                        $fatal(1, "trend saturation");
                    if (corrections !== 16'h2111) $fatal(1, "persistent timing");
                    result_ready = 1;
                    query(0,0,1,0);
                    query(1,3,0,1);
                    if (result[111:88] !== {8'd3,16'd1} || result[63:48] !== 2)
                        $fatal(1, "eviction range");
                    query(2,0,0,0);
                end
                18: begin
                    stroke(6);
                    stroke(6);
                    stroke(6);
                    if (corrections !== 8) $fatal(1, "fault correction");
                    command(5,0);
                    step;
                    if (finish_light !== 3 || state !== 5) $fatal(1, "close");
                    command(0,5);
                    configure(2, 1000, 2);
                    command(0,0);
                    if (observed !== 0 || corrections !== 0) $fatal(1, "old class");
                    stroke(0);
                    query(3,2,0,1);
                    if (result[23:16] !== 3 || result[7:0] !== 3)
                        $fatal(1, "previous class");
                end
                19: begin
                    stroke(0);
                    settle;
                    while (!frame_start) step;
                    if (visible_key !== {8'd1,16'd1} || progress !== 81)
                        $fatal(1, "panel progress");
                    if (panel_columns !== 1) $fatal(1, "bar length");
                    scan_tick = 0;
                    stroke(4);
                    repeat (14) step;
                    if (visible_key !== {8'd1,16'd1}) $fatal(1, "torn panel");
                    scan_tick = 1;
                    repeat (8) step;
                    if (visible_key !== {8'd2,16'd1}) $fatal(1, "panel pending");
                end
                default: $fatal(1, "unknown case");
            endcase
            settle;
            $display("RESULT case=%0d run=%0d beats=%0d distance=%0d finish=%0d sent=%0d stalls=%0d history=%0d trend=%h",
                scenario,health[127:112],commits,distance,finish_light,frames,
                health[47:32],health[12:9],corrections);
        end
    endtask

    integer scenario;
    reg [8*512-1:0] dump;
    initial begin
        if ($value$plusargs("vcd=%s", dump)) begin
            $dumpfile(dump);
            $dumpvars(0, regatta);
        end
        if ($test$plusargs("all")) begin
            for (scenario = 0; scenario < 20; scenario = scenario + 1)
                exercise(scenario);
        end else if ($value$plusargs("case=%d", scenario)) begin
            exercise(scenario);
        end else begin
            exercise(0);
        end
        $display("PASS regatta");
        $finish;
    end
endmodule
