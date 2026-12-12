module trainer (
    input wire clk,
    input wire reset,
    input wire cmd_valid,
    output wire cmd_ready,
    input wire [2:0] cmd,
    input wire [127:0] settings,
    output wire reply_valid,
    input wire reply_ready,
    output wire [3:0] reply_code,
    input wire [31:0] samples,
    input wire [3:0] present,
    output wire taking,
    output wire [7:0] index,
    output wire [2:0] state,
    output wire [7:0] beat,
    output wire [23:0] distance,
    output wire committed,
    output wire [255:0] report,
    output wire live_valid,
    input wire live_ready,
    output wire [255:0] live_data,
    output wire tx_valid,
    input wire tx_ready,
    output wire [7:0] tx_data,
    output wire tx_first,
    output wire tx_last,
    input wire query_valid,
    output wire query_ready,
    input wire [1:0] selector,
    input wire [15:0] run_id,
    input wire [7:0] query_beat,
    input wire [2:0] age,
    input wire [1:0] page,
    input wire [1:0] seat,
    output wire result_valid,
    input wire result_ready,
    output wire found,
    output wire [255:0] result,
    output wire [23:0] result_key,
    input wire coach_tick,
    output wire [3:0] ease,
    output wire [3:0] press,
    output wire [3:0] check_seat,
    output wire [3:0] move_earlier,
    output wire [3:0] move_later,
    output wire [3:0] contact,
    output wire [3:0] cue_latched,
    output wire [1:0] finish_light,
    output wire best_light,
    output wire [3:0] ticks_left,
    output wire cue_active,
    input wire scan_tick,
    output wire [2:0] panel_row,
    output wire [15:0] panel_columns,
    output wire [23:0] visible_key,
    output wire [9:0] progress,
    output wire visible,
    output wire frame_start,
    output wire [15:0] skipped,
    output wire [15:0] seat_errors,
    output wire [15:0] early_count,
    output wire [15:0] late_count,
    output wire [15:0] ease_count,
    output wire [15:0] corrections,
    output wire [3:0] observed,
    output wire [127:0] health
);
    wire [127:0] config_now;
    wire open;
    wire drum;
    wire ending;
    wire space;
    wire aborted;
    wire manual;
    wire terminal;
    wire [15:0] refused;
    wire [15:0] waits;
    wire [15:0] run_number = config_now[15:0];
    wire [23:0] target = config_now[111:88];

    helm controller (
        .clk(clk),
        .reset(reset),
        .cmd_valid(cmd_valid),
        .cmd(cmd),
        .settings(settings),
        .cmd_ready(cmd_ready),
        .reply_valid(reply_valid),
        .reply_ready(reply_ready),
        .reply_code(reply_code),
        .space(space),
        .final_result(terminal),
        .start_session(open),
        .begin_beat(drum),
        .taking(taking),
        .ending(ending),
        .publish(committed),
        .aborted(aborted),
        .manual(manual),
        .index(index),
        .beat(beat),
        .active(config_now),
        .state(state),
        .refused(refused),
        .waits(waits)
    );

    wire [3:0] eligible;
    wire [3:0] wet;
    wire [31:0] peaks;
    wire [63:0] areas;
    wire [31:0] faults;
    wire [383:0] detail;
    wire clear = open || drum || ending;
    genvar lane;
    generate
        for (lane = 0; lane < 4; lane = lane + 1) begin: stations
            wire [7:0] peak;
            wire [7:0] first;
            wire [7:0] last;
            wire [7:0] width;
            wire [7:0] missing;
            wire [7:0] first_gap;
            wire [7:0] strokes;
            wire [15:0] excess;

            oar sensor (
                .clk(clk),
                .reset(reset),
                .clear(clear),
                .taking(taking),
                .index(index),
                .sample(samples[lane*8 +: 8]),
                .present(present[lane]),
                .attack(config_now[31:24]),
                .release_level(config_now[39:32]),
                .min_width(config_now[47:40]),
                .min_area(config_now[63:48]),
                .eligible(eligible[lane]),
                .peak_at(peaks[lane*8 +: 8]),
                .peak(peak),
                .area(areas[lane*16 +: 16]),
                .first(first),
                .last(last),
                .width(width),
                .missing(missing),
                .faults(faults[lane*8 +: 8]),
                .first_gap(first_gap),
                .strokes(strokes),
                .excess(excess),
                .wet(wet[lane])
            );
            assign detail[lane*96 +: 96] = {
                excess,
                strokes,
                first_gap,
                missing,
                width,
                last,
                first,
                peak,
                peaks[lane*8 +: 8],
                areas[lane*16 +: 16]
            };
        end
    endgenerate

    wire [16:0] port;
    wire [16:0] starboard;
    wire [16:0] difference;
    wire [7:0] spread;
    wire [3:0] leaders;
    wire [3:0] laggards;
    wire port_heavy;
    wire clean;
    wire aligned;
    wire balanced;
    wire qualified;
    wire [17:0] thrust;
    wire [3:0] cue;

    crew coordination (
        .eligible(eligible),
        .peaks(peaks),
        .areas(areas),
        .skew_limit(config_now[71:64]),
        .balance_limit(config_now[87:72]),
        .aborted(aborted),
        .manual(manual),
        .port(port),
        .starboard(starboard),
        .difference(difference),
        .spread(spread),
        .leaders(leaders),
        .laggards(laggards),
        .port_heavy(port_heavy),
        .clean(clean),
        .aligned(aligned),
        .balanced(balanced),
        .qualified(qualified),
        .thrust(thrust),
        .cue(cue)
    );

    wire [23:0] updated_distance;
    wire [17:0] credit;
    wire [7:0] streak;
    wire [7:0] best;
    wire [7:0] good;
    wire [7:0] best_end;
    wire hit;
    wire expired;
    wire [7:0] invalid;
    wire [7:0] cancelled;
    wire [7:0] skewed;
    wire [7:0] uneven;
    wire [31:0] misses;
    wire [7:0] worst_skew;
    wire [16:0] worst_bias;
    wire [7:0] strongest_at;
    wire [17:0] strongest;
    wire [25:0] total;
    wire [7:0] attempts;

    course race (
        .clk(clk),
        .reset(reset),
        .open(open),
        .commit(committed),
        .manual(manual),
        .aborted(aborted),
        .clean(clean),
        .aligned(aligned),
        .balanced(balanced),
        .qualified(qualified),
        .thrust(thrust),
        .spread(spread),
        .imbalance(difference),
        .eligible(eligible),
        .goal(target),
        .limit(config_now[119:112]),
        .beat(beat),
        .distance(distance),
        .next_distance(updated_distance),
        .credit(credit),
        .next_streak(streak),
        .next_best(best),
        .next_good(good),
        .next_best_end(best_end),
        .hit(hit),
        .expired(expired),
        .terminal(terminal),
        .next_invalid(invalid),
        .next_cancelled(cancelled),
        .next_skewed(skewed),
        .next_uneven(uneven),
        .next_misses(misses),
        .next_worst_skew(worst_skew),
        .next_worst_bias(worst_bias),
        .next_fastest(strongest_at),
        .next_strongest(strongest),
        .next_total(total),
        .next_attempts(attempts)
    );

    assign report[15:0] = run_number;
    assign report[23:16] = beat;
    assign report[31:24] = {
        hit, expired, manual, aborted, qualified, aligned, balanced, clean
    };
    assign report[55:32] = updated_distance;
    assign report[73:56] = credit;
    assign report[77:74] = cue;
    assign report[78] = port_heavy;
    assign report[79] = terminal;
    assign report[87:80] = streak;
    assign report[95:88] = best;
    assign report[103:96] = spread;
    assign report[120:104] = port;
    assign report[137:121] = starboard;
    assign report[154:138] = difference;
    assign report[158:155] = leaders;
    assign report[162:159] = laggards;
    assign report[194:163] = peaks;
    assign report[226:195] = faults;
    assign report[234:227] = good;
    assign report[242:235] = best_end;
    assign report[247:243] = 0;
    assign report[251:248] = eligible;
    assign report[255:252] = 0;

    wire [255:0] summary;
    assign summary[7:0] = attempts;
    assign summary[15:8] = good;
    assign summary[23:16] = invalid;
    assign summary[31:24] = cancelled;
    assign summary[39:32] = skewed;
    assign summary[47:40] = uneven;
    assign summary[79:48] = misses;
    assign summary[87:80] = worst_skew;
    assign summary[104:88] = worst_bias;
    assign summary[112:105] = strongest_at;
    assign summary[130:113] = strongest;
    assign summary[156:131] = total;
    assign summary[180:157] = updated_distance;
    assign summary[204:181] = target;
    assign summary[212:205] = streak;
    assign summary[220:213] = best;
    assign summary[228:221] = best_end;
    assign summary[236:229] = config_now[119:112];
    assign summary[252:237] = run_number;
    assign summary[255:253] = {hit, expired, manual};

    wire [2:0] live_count;
    wire [2:0] wire_count;
    wire [2:0] high_water;
    wire [15:0] live_stalls;
    wire [15:0] wire_stalls;
    wire [15:0] sent;
    wire [15:0] evictions;
    wire [3:0] retained;
    wire record_valid;
    wire record_ready;
    wire [255:0] record_data;

    outbox results (
        .clk(clk),
        .reset(reset),
        .push(committed),
        .item(report),
        .space(space),
        .live_valid(live_valid),
        .live_ready(live_ready),
        .live_data(live_data),
        .wire_valid(record_valid),
        .wire_ready(record_ready),
        .wire_data(record_data),
        .live_count(live_count),
        .wire_count(wire_count),
        .high_water(high_water),
        .live_stalls(live_stalls),
        .wire_stalls(wire_stalls)
    );

    telemetry recorder (
        .clk(clk),
        .reset(reset),
        .valid(record_valid),
        .ready(record_ready),
        .record(record_data),
        .tx_valid(tx_valid),
        .tx_ready(tx_ready),
        .tx_data(tx_data),
        .tx_last(tx_last),
        .tx_first(tx_first),
        .sent(sent)
    );

    logbook archive (
        .clk(clk),
        .reset(reset),
        .commit(committed),
        .record(report),
        .detail(detail),
        .totals(summary),
        .query_valid(query_valid),
        .query_ready(query_ready),
        .selector(selector),
        .run_id(run_id),
        .beat(query_beat),
        .age(age),
        .page(page),
        .seat(seat),
        .result_valid(result_valid),
        .result_ready(result_ready),
        .found(found),
        .result(result),
        .result_key(result_key),
        .retained(retained),
        .evictions(evictions)
    );

    reg [7:0] prior_best;
    always @(posedge clk) begin
        if (reset || open)
            prior_best <= 0;
        else if (committed)
            prior_best <= best;
    end

    coach guidance (
        .clk(clk),
        .reset(reset),
        .open(open),
        .drum(drum),
        .taking(taking),
        .wet(wet),
        .present(present),
        .commit(committed),
        .cue(cue),
        .eligible(eligible),
        .early(leaders),
        .late(laggards),
        .port_heavy(port_heavy),
        .hit(hit),
        .expired(expired),
        .manual(manual),
        .streak(streak),
        .prior_best(prior_best),
        .tick(coach_tick),
        .ease(ease),
        .press(press),
        .check_seat(check_seat),
        .move_earlier(move_earlier),
        .move_later(move_later),
        .contact(contact),
        .cue_latched(cue_latched),
        .finish_light(finish_light),
        .best_light(best_light),
        .ticks_left(ticks_left),
        .active(cue_active)
    );

    debrief trends (
        .clk(clk),
        .reset(reset),
        .open(open),
        .commit(committed),
        .manual(manual),
        .aborted(aborted),
        .clean(clean),
        .aligned(aligned),
        .balanced(balanced),
        .eligible(eligible),
        .leaders(leaders),
        .laggards(laggards),
        .port_heavy(port_heavy),
        .seat_errors(seat_errors),
        .early_count(early_count),
        .late_count(late_count),
        .ease_count(ease_count),
        .corrections(corrections),
        .observed(observed)
    );

    panel board (
        .clk(clk),
        .reset(reset),
        .open(open),
        .new_run(settings[15:0]),
        .commit(committed),
        .record(report),
        .target(target),
        .scan_tick(scan_tick),
        .row(panel_row),
        .columns(panel_columns),
        .visible_key(visible_key),
        .progress(progress),
        .visible(visible),
        .frame_start(frame_start),
        .skipped(skipped)
    );

    assign health[2:0] = live_count;
    assign health[5:3] = wire_count;
    assign health[8:6] = high_water;
    assign health[12:9] = retained;
    assign health[15:13] = state;
    assign health[31:16] = refused;
    assign health[47:32] = waits;
    assign health[63:48] = live_stalls;
    assign health[79:64] = wire_stalls;
    assign health[95:80] = sent;
    assign health[111:96] = evictions;
    assign health[127:112] = run_number;
endmodule
