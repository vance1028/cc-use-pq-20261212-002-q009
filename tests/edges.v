module edges;
    reg clk = 0;
    reg reset = 1;
    always #5 clk = !clk;

    task step;
        begin
            @(posedge clk);
            #1;
        end
    endtask

    reg clear = 0;
    reg taking = 0;
    reg present = 1;
    reg [7:0] index = 0;
    reg [7:0] sample = 0;
    wire [7:0] first, last, peak_at, peak, width, strokes;
    wire [7:0] missing, first_gap, faults;
    wire [15:0] area, excess;
    wire eligible, wet;

    oar paddle (
        .attack(8'd40),
        .release_level(8'd10),
        .min_width(8'd2),
        .min_area(16'd51),
        .*
    );

    task start;
        begin
            clear = 1;
            step;
            clear = 0;
            taking = 1;
            index = 0;
            if (faults !== 2 || last !== 255 || first_gap !== 255)
                $fatal(1,"stale seat");
        end
    endtask

    task feed;
        input [7:0] force_in;
        input have;
        input contact;
        begin
            sample = force_in;
            present = have;
            #1;
            if (wet !== contact) $fatal(1,"contact at %d",index);
            step;
            index = index + 1'b1;
        end
    endtask

    reg cmd_valid = 0;
    reg [2:0] cmd = 0;
    reg [127:0] settings;
    reg reply_ready = 1;
    reg space = 1;
    reg final_result = 0;
    wire cmd_ready, reply_valid, sampling, publish;
    wire [3:0] reply_code;
    wire [2:0] state;
    wire [15:0] refused, waits;
    wire [127:0] active;
    wire [7:0] position, beat;
    wire start_session, begin_beat, ending, aborted, manual;
    helm controls (.index(position), .taking(sampling), .*);

    localparam [127:0] NORMAL = {
        8'd0,8'd255,24'hffffff,16'hffff,8'd2,16'd510,
        8'd2,8'd10,8'd40,8'd3,16'd1
    };

    task send;
        input [2:0] op;
        input [127:0] cfg;
        input [3:0] code;
        begin
            settings = cfg;
            cmd_valid = 1;
            cmd = op;
            #1;
            if (!cmd_ready) $fatal(1,"unexpected block");
            step;
            cmd_valid = 0;
            if (!reply_valid || reply_code !== code)
                $fatal(1,"command %d returned %d expected %d",op,reply_code,code);
            #1;
        end
    endtask

    initial begin
        step;
        reset = 0;
        start;
        feed(39,1,0);
        feed(40,1,1);
        feed(11,1,1);
        feed(10,1,0);
        if (!eligible || first !== 1 || last !== 3 || area !== 51)
            $fatal(1,"closed threshold");
        feed(255,1,1);
        feed(100,1,1);
        feed(0,1,0);
        feed(200,1,1);
        feed(0,1,0);
        if (excess !== 555 || area !== 51 || strokes !== 3 || faults !== 32)
            $fatal(1,"repeat contamination");
        start;
        feed(45,1,1);
        feed(0,0,0);
        feed(255,0,0);
        feed(45,1,1);
        feed(0,1,0);
        if (missing !== 2 || first_gap !== 1 || area !== 90 ||
            width !== 2 || faults !== 1 || peak_at !== 0)
            $fatal(1,"gap retained evidence");
        start;
        repeat (255) feed(255,1,1);
        if (area !== 65025 || width !== 255 || faults !== 16)
            $fatal(1,"max excursion");
        start;
        repeat (255) feed(0,0,0);
        if (missing !== 255 || first_gap !== 0 || faults !== 3)
            $fatal(1,"missing counter");
        taking = 0;
        feed(255,1,0);
        if (first !== 255) $fatal(1,"out of window");

        send(0, NORMAL | (128'd1 << 120),6);
        send(0, NORMAL ^ 1,5);
        send(0, NORMAL | (128'd40 << 32),2);
        send(0, NORMAL | (128'd1 << 48),3);
        send(0, NORMAL | (128'd1 << 64),3);
        send(0, NORMAL ^ (128'd255 << 112),4);
        send(7, NORMAL,7);
        send(1, NORMAL,1);
        if (refused !== 8 || state !== 0 || active !== 0)
            $fatal(1,"refusal changed session");
        send(0,NORMAL,0);
        reply_ready = 0;
        cmd_valid = 1;
        cmd = 1;
        settings = 0;
        repeat (3) begin
            step;
            if (cmd_ready || !reply_valid || reply_code !== 0 || beat !== 0)
                $fatal(1,"reply not held");
        end
        space = 0;
        reply_ready = 1;
        repeat (4) step;
        if (waits !== 4 || sampling || active !== NORMAL)
            $fatal(1,"premature start");
        space = 1;
        step;
        cmd_valid = 0;
        if (!sampling || beat !== 1) $fatal(1,"drum lost");
        send(3,0,1);
        if (position !== 1 || !sampling) $fatal(1,"pause interrupted sampling");
        step;
        send(2,0,0);
        if (!aborted || !publish || sampling) $fatal(1,"last cancel");
        step;
        send(1,0,0);
        reset = 1;
        step;
        if (state !== 0 || sampling || publish || reply_valid || beat !== 0)
            $fatal(1,"reset midstream");
        reset = 0;
        send(0,NORMAL,0);
        send(5,0,0);
        if (!manual || !publish || aborted) $fatal(1,"stale cancel");
        final_result = 1;
        step;
        send(0,NORMAL,5);
        send(0,NORMAL+1,0);
        if (active !== NORMAL+1 || beat !== 0) $fatal(1,"replacement");
        $display("PASS edges");
        $finish;
    end
endmodule
