`timescale 1ns/1ps
module tb_butch_differential;
  reg  resetl = 0;
  reg  clk = 0;
  reg  cart_ce_n = 0;
  reg  cd_en = 0;
  reg  cd_ex = 0;
  reg  cd_latency_en = 0;
  reg  aud_sess = 0;
  reg  eoe0l = 0;
  reg  eoe1l = 0;
  reg  ewe0l = 0;
  reg  ewe2l = 0;
  reg [23:0] ain = 0;
  reg [31:0] din = 0;
  reg [63:0] aud_in = 0;
  reg [63:0] aud_cmp = 0;
  reg  audwaitl = 0;
  reg  aud_cbusy = 0;
  reg [63:0] cdg_in = 0;
  reg [9:0] toc_addr = 0;
  reg [15:0] toc_data = 0;
  reg  toc_wr = 0;
  reg  toc_done = 0;
  reg  force_music_cd = 0;
  reg  maxc = 0;
  reg  eeprom_din = 0;
  reg  dohacks = 0;
  reg  cd_valid = 0;
  reg  cd_sector2448 = 0;
  reg  sys_clk = 0;
  wire [31:0] old_dout, new_dout;
  wire  old_doe, new_doe;
  wire  old_i2srxd, new_i2srxd;
  wire  old_sen, new_sen;
  wire  old_sck, new_sck;
  wire  old_ws, new_ws;
  wire  old_eint, new_eint;
  wire  old_override, new_override;
  wire [29:0] old_audbus_out, new_audbus_out;
  wire  old_aud_ce, new_aud_ce;
  wire [23:0] old_addr_ch3, new_addr_ch3;
  wire  old_eeprom_cs, new_eeprom_cs;
  wire  old_eeprom_sk, new_eeprom_sk;
  wire  old_eeprom_dout, new_eeprom_dout;
  wire  old_hackbus, new_hackbus;
  wire  old_hackbus1, new_hackbus1;
  wire  old_hackbus2, new_hackbus2;
  wire  old_overflowo, new_overflowo;
  wire  old_underflowo, new_underflowo;
  wire  old_errflowo, new_errflowo;
  wire  old_unhandledo, new_unhandledo;
  _butch_reference reference (
    .resetl(resetl),
    .clk(clk),
    .cart_ce_n(cart_ce_n),
    .cd_en(cd_en),
    .cd_ex(cd_ex),
    .cd_latency_en(cd_latency_en),
    .aud_sess(aud_sess),
    .eoe0l(eoe0l),
    .eoe1l(eoe1l),
    .ewe0l(ewe0l),
    .ewe2l(ewe2l),
    .ain(ain),
    .din(din),
    .dout(old_dout),
    .doe(old_doe),
    .i2srxd(old_i2srxd),
    .sen(old_sen),
    .sck(old_sck),
    .ws(old_ws),
    .eint(old_eint),
    .override(old_override),
    .audbus_out(old_audbus_out),
    .aud_in(aud_in),
    .aud_cmp(aud_cmp),
    .aud_ce(old_aud_ce),
    .audwaitl(audwaitl),
    .aud_cbusy(aud_cbusy),
    .cdg_in(cdg_in),
    .toc_addr(toc_addr),
    .toc_data(toc_data),
    .toc_wr(toc_wr),
    .toc_done(toc_done),
    .force_music_cd(force_music_cd),
    .maxc(maxc),
    .addr_ch3(old_addr_ch3),
    .eeprom_cs(old_eeprom_cs),
    .eeprom_sk(old_eeprom_sk),
    .eeprom_dout(old_eeprom_dout),
    .eeprom_din(eeprom_din),
    .dohacks(dohacks),
    .hackbus(old_hackbus),
    .hackbus1(old_hackbus1),
    .hackbus2(old_hackbus2),
    .overflowo(old_overflowo),
    .underflowo(old_underflowo),
    .errflowo(old_errflowo),
    .unhandledo(old_unhandledo),
    .cd_valid(cd_valid),
    .cd_sector2448(cd_sector2448),
    .sys_clk(sys_clk)
  );
  _butch candidate (
    .resetl(resetl),
    .clk(clk),
    .cart_ce_n(cart_ce_n),
    .cd_en(cd_en),
    .cd_ex(cd_ex),
    .cd_latency_en(cd_latency_en),
    .aud_sess(aud_sess),
    .eoe0l(eoe0l),
    .eoe1l(eoe1l),
    .ewe0l(ewe0l),
    .ewe2l(ewe2l),
    .ain(ain),
    .din(din),
    .dout(new_dout),
    .doe(new_doe),
    .i2srxd(new_i2srxd),
    .sen(new_sen),
    .sck(new_sck),
    .ws(new_ws),
    .eint(new_eint),
    .override(new_override),
    .audbus_out(new_audbus_out),
    .aud_in(aud_in),
    .aud_cmp(aud_cmp),
    .aud_ce(new_aud_ce),
    .audwaitl(audwaitl),
    .aud_cbusy(aud_cbusy),
    .cdg_in(cdg_in),
    .toc_addr(toc_addr),
    .toc_data(toc_data),
    .toc_wr(toc_wr),
    .toc_done(toc_done),
    .force_music_cd(force_music_cd),
    .maxc(maxc),
    .addr_ch3(new_addr_ch3),
    .eeprom_cs(new_eeprom_cs),
    .eeprom_sk(new_eeprom_sk),
    .eeprom_dout(new_eeprom_dout),
    .eeprom_din(eeprom_din),
    .dohacks(dohacks),
    .hackbus(new_hackbus),
    .hackbus1(new_hackbus1),
    .hackbus2(new_hackbus2),
    .overflowo(new_overflowo),
    .underflowo(new_underflowo),
    .errflowo(new_errflowo),
    .unhandledo(new_unhandledo),
    .cd_valid(cd_valid),
    .cd_sector2448(cd_sector2448),
    .sys_clk(sys_clk)
  );

  integer phase=0, cycles=0, check_i, commands=0;
  integer scenario, op, k, track, step, random_seed=32'h4a414755;
  reg [7:0] params [0:9];
  reg [31:0] random_word;
  always #5 sys_clk=~sys_clk;
  always @(posedge sys_clk) begin
    phase <= (phase+1)&3;
    clk <= (phase == 3);
    cycles = cycles+1;
    #1;
    if (old_dout !== new_dout) $fatal(1,"output dout mismatch at cycle %0d",cycles);
    if (old_doe !== new_doe) $fatal(1,"output doe mismatch at cycle %0d",cycles);
    if (old_i2srxd !== new_i2srxd) $fatal(1,"output i2srxd mismatch at cycle %0d",cycles);
    if (old_sen !== new_sen) $fatal(1,"output sen mismatch at cycle %0d",cycles);
    if (old_sck !== new_sck) $fatal(1,"output sck mismatch at cycle %0d",cycles);
    if (old_ws !== new_ws) $fatal(1,"output ws mismatch at cycle %0d",cycles);
    if (old_eint !== new_eint) $fatal(1,"output eint mismatch at cycle %0d",cycles);
    if (old_override !== new_override) $fatal(1,"output override mismatch at cycle %0d",cycles);
    if (old_audbus_out !== new_audbus_out) $fatal(1,"output audbus_out mismatch at cycle %0d",cycles);
    if (old_aud_ce !== new_aud_ce) $fatal(1,"output aud_ce mismatch at cycle %0d",cycles);
    if (old_addr_ch3 !== new_addr_ch3) $fatal(1,"output addr_ch3 mismatch at cycle %0d",cycles);
    if (old_eeprom_cs !== new_eeprom_cs) $fatal(1,"output eeprom_cs mismatch at cycle %0d",cycles);
    if (old_eeprom_sk !== new_eeprom_sk) $fatal(1,"output eeprom_sk mismatch at cycle %0d",cycles);
    if (old_eeprom_dout !== new_eeprom_dout) $fatal(1,"output eeprom_dout mismatch at cycle %0d",cycles);
    if (old_hackbus !== new_hackbus) $fatal(1,"output hackbus mismatch at cycle %0d",cycles);
    if (old_hackbus1 !== new_hackbus1) $fatal(1,"output hackbus1 mismatch at cycle %0d",cycles);
    if (old_hackbus2 !== new_hackbus2) $fatal(1,"output hackbus2 mismatch at cycle %0d",cycles);
    if (old_overflowo !== new_overflowo) $fatal(1,"output overflowo mismatch at cycle %0d",cycles);
    if (old_underflowo !== new_underflowo) $fatal(1,"output underflowo mismatch at cycle %0d",cycles);
    if (old_errflowo !== new_errflowo) $fatal(1,"output errflowo mismatch at cycle %0d",cycles);
    if (old_unhandledo !== new_unhandledo) $fatal(1,"output unhandledo mismatch at cycle %0d",cycles);
    if (reference.ds_resp_idx !== candidate.ds_resp_idx) $fatal(1,"state ds_resp_idx mismatch at cycle %0d",cycles);
    if (reference.ds_resp_size !== candidate.ds_resp_size) $fatal(1,"state ds_resp_size mismatch at cycle %0d",cycles);
    if (reference.ds_resp_loop !== candidate.ds_resp_loop) $fatal(1,"state ds_resp_loop mismatch at cycle %0d",cycles);
    if (reference.updresp !== candidate.updresp) $fatal(1,"state updresp mismatch at cycle %0d",cycles);
    if (reference.updrespa !== candidate.updrespa) $fatal(1,"state updrespa mismatch at cycle %0d",cycles);
    if (reference.updpaus !== candidate.updpaus) $fatal(1,"state updpaus mismatch at cycle %0d",cycles);
    if (reference.rframes !== candidate.rframes) $fatal(1,"state rframes mismatch at cycle %0d",cycles);
    if (reference.rseconds !== candidate.rseconds) $fatal(1,"state rseconds mismatch at cycle %0d",cycles);
    if (reference.rminutes !== candidate.rminutes) $fatal(1,"state rminutes mismatch at cycle %0d",cycles);
    if (reference.aframes !== candidate.aframes) $fatal(1,"state aframes mismatch at cycle %0d",cycles);
    if (reference.aseconds !== candidate.aseconds) $fatal(1,"state aseconds mismatch at cycle %0d",cycles);
    if (reference.aminutes !== candidate.aminutes) $fatal(1,"state aminutes mismatch at cycle %0d",cycles);
    if (reference.atrack !== candidate.atrack) $fatal(1,"state atrack mismatch at cycle %0d",cycles);
    if (reference.subq_tno !== candidate.subq_tno) $fatal(1,"state subq_tno mismatch at cycle %0d",cycles);
    if (reference.subq_index !== candidate.subq_index) $fatal(1,"state subq_index mismatch at cycle %0d",cycles);
    if (reference.crc1 !== candidate.crc1) $fatal(1,"state crc1 mismatch at cycle %0d",cycles);
    if (reference.crc0 !== candidate.crc0) $fatal(1,"state crc0 mismatch at cycle %0d",cycles);
    if (reference.crc !== candidate.crc) $fatal(1,"state crc mismatch at cycle %0d",cycles);
    if (reference.recrc !== candidate.recrc) $fatal(1,"state recrc mismatch at cycle %0d",cycles);
    if (reference.subidx !== candidate.subidx) $fatal(1,"state subidx mismatch at cycle %0d",cycles);
    if (reference.sub_chunk_count !== candidate.sub_chunk_count) $fatal(1,"state sub_chunk_count mismatch at cycle %0d",cycles);
    if (reference.subcode_irq_pending !== candidate.subcode_irq_pending) $fatal(1,"state subcode_irq_pending mismatch at cycle %0d",cycles);
    if (reference.frame_irq_pending !== candidate.frame_irq_pending) $fatal(1,"state frame_irq_pending mismatch at cycle %0d",cycles);
    if (reference.gsubidx !== candidate.gsubidx) $fatal(1,"state gsubidx mismatch at cycle %0d",cycles);
    if (reference.crcidx !== candidate.crcidx) $fatal(1,"state crcidx mismatch at cycle %0d",cycles);
    if (reference.i2s_rfifopos !== candidate.i2s_rfifopos) $fatal(1,"state i2s_rfifopos mismatch at cycle %0d",cycles);
    if (reference.i2s_wfifopos !== candidate.i2s_wfifopos) $fatal(1,"state i2s_wfifopos mismatch at cycle %0d",cycles);
    if (reference.fifo_inc !== candidate.fifo_inc) $fatal(1,"state fifo_inc mismatch at cycle %0d",cycles);
    if (reference.aud_add !== candidate.aud_add) $fatal(1,"state aud_add mismatch at cycle %0d",cycles);
    if (reference.aud_adds !== candidate.aud_adds) $fatal(1,"state aud_adds mismatch at cycle %0d",cycles);
    if (reference.track_idx !== candidate.track_idx) $fatal(1,"state track_idx mismatch at cycle %0d",cycles);
    if (reference.aud_rd !== candidate.aud_rd) $fatal(1,"state aud_rd mismatch at cycle %0d",cycles);
    if (reference.old_aud_rd !== candidate.old_aud_rd) $fatal(1,"state old_aud_rd mismatch at cycle %0d",cycles);
    if (reference.old_aud_rd2 !== candidate.old_aud_rd2) $fatal(1,"state old_aud_rd2 mismatch at cycle %0d",cycles);
    if (reference.old_aud_rd3 !== candidate.old_aud_rd3) $fatal(1,"state old_aud_rd3 mismatch at cycle %0d",cycles);
    if (reference.hackwait !== candidate.hackwait) $fatal(1,"state hackwait mismatch at cycle %0d",cycles);
    if (reference.add_ch3 !== candidate.add_ch3) $fatal(1,"state add_ch3 mismatch at cycle %0d",cycles);
    if (reference.max_ch3 !== candidate.max_ch3) $fatal(1,"state max_ch3 mismatch at cycle %0d",cycles);
    if (reference.old_doe_ds !== candidate.old_doe_ds) $fatal(1,"state old_doe_ds mismatch at cycle %0d",cycles);
    if (reference.old_doe_dsc !== candidate.old_doe_dsc) $fatal(1,"state old_doe_dsc mismatch at cycle %0d",cycles);
    if (reference.old_doe_suba !== candidate.old_doe_suba) $fatal(1,"state old_doe_suba mismatch at cycle %0d",cycles);
    if (reference.old_doe_subb !== candidate.old_doe_subb) $fatal(1,"state old_doe_subb mismatch at cycle %0d",cycles);
    if (reference.old_doe_sbcntrl !== candidate.old_doe_sbcntrl) $fatal(1,"state old_doe_sbcntrl mismatch at cycle %0d",cycles);
    if (reference.old_doe_fif !== candidate.old_doe_fif) $fatal(1,"state old_doe_fif mismatch at cycle %0d",cycles);
    if (reference.old_fif_a1 !== candidate.old_fif_a1) $fatal(1,"state old_fif_a1 mismatch at cycle %0d",cycles);
    if (reference.old_ws !== candidate.old_ws) $fatal(1,"state old_ws mismatch at cycle %0d",cycles);
    if (reference.cur_samples !== candidate.cur_samples) $fatal(1,"state cur_samples mismatch at cycle %0d",cycles);
    if (reference.cur_frames !== candidate.cur_frames) $fatal(1,"state cur_frames mismatch at cycle %0d",cycles);
    if (reference.cur_seconds !== candidate.cur_seconds) $fatal(1,"state cur_seconds mismatch at cycle %0d",cycles);
    if (reference.cur_minutes !== candidate.cur_minutes) $fatal(1,"state cur_minutes mismatch at cycle %0d",cycles);
    if (reference.cur_rframes !== candidate.cur_rframes) $fatal(1,"state cur_rframes mismatch at cycle %0d",cycles);
    if (reference.cur_rseconds !== candidate.cur_rseconds) $fatal(1,"state cur_rseconds mismatch at cycle %0d",cycles);
    if (reference.cur_rminutes !== candidate.cur_rminutes) $fatal(1,"state cur_rminutes mismatch at cycle %0d",cycles);
    if (reference.cur_aframes !== candidate.cur_aframes) $fatal(1,"state cur_aframes mismatch at cycle %0d",cycles);
    if (reference.cur_aseconds !== candidate.cur_aseconds) $fatal(1,"state cur_aseconds mismatch at cycle %0d",cycles);
    if (reference.cur_aminutes !== candidate.cur_aminutes) $fatal(1,"state cur_aminutes mismatch at cycle %0d",cycles);
    if (reference.old_upd_frames !== candidate.old_upd_frames) $fatal(1,"state old_upd_frames mismatch at cycle %0d",cycles);
    if (reference.upd_frames !== candidate.upd_frames) $fatal(1,"state upd_frames mismatch at cycle %0d",cycles);
    if (reference.upd_seconds !== candidate.upd_seconds) $fatal(1,"state upd_seconds mismatch at cycle %0d",cycles);
    if (reference.upd_minutes !== candidate.upd_minutes) $fatal(1,"state upd_minutes mismatch at cycle %0d",cycles);
    if (reference.valid !== candidate.valid) $fatal(1,"state valid mismatch at cycle %0d",cycles);
    if (reference.sdin !== candidate.sdin) $fatal(1,"state sdin mismatch at cycle %0d",cycles);
    if (reference.sdin3 !== candidate.sdin3) $fatal(1,"state sdin3 mismatch at cycle %0d",cycles);
    if (reference.sdin4 !== candidate.sdin4) $fatal(1,"state sdin4 mismatch at cycle %0d",cycles);
    if (reference.spinpause !== candidate.spinpause) $fatal(1,"state spinpause mismatch at cycle %0d",cycles);
    if (reference.pause !== candidate.pause) $fatal(1,"state pause mismatch at cycle %0d",cycles);
    if (reference.pause_mode_indicator !== candidate.pause_mode_indicator) $fatal(1,"state pause_mode_indicator mismatch at cycle %0d",cycles);
    if (reference.stop !== candidate.stop) $fatal(1,"state stop mismatch at cycle %0d",cycles);
    if (reference.splay !== candidate.splay) $fatal(1,"state splay mismatch at cycle %0d",cycles);
    if (reference.play !== candidate.play) $fatal(1,"state play mismatch at cycle %0d",cycles);
    if (reference.old_play !== candidate.old_play) $fatal(1,"state old_play mismatch at cycle %0d",cycles);
    if (reference.old_clk !== candidate.old_clk) $fatal(1,"state old_clk mismatch at cycle %0d",cycles);
    if (reference.old_resetl !== candidate.old_resetl) $fatal(1,"state old_resetl mismatch at cycle %0d",cycles);
    if (reference.cntr !== candidate.cntr) $fatal(1,"state cntr mismatch at cycle %0d",cycles);
    if (reference.mode !== candidate.mode) $fatal(1,"state mode mismatch at cycle %0d",cycles);
    if (reference.play_title_pending_rsp !== candidate.play_title_pending_rsp) $fatal(1,"state play_title_pending_rsp mismatch at cycle %0d",cycles);
    if (reference.play_title_pending_track !== candidate.play_title_pending_track) $fatal(1,"state play_title_pending_track mismatch at cycle %0d",cycles);
    if (reference.title_len_pending_rsp !== candidate.title_len_pending_rsp) $fatal(1,"state title_len_pending_rsp mismatch at cycle %0d",cycles);
    if (reference.ab_found_pending_rsp !== candidate.ab_found_pending_rsp) $fatal(1,"state ab_found_pending_rsp mismatch at cycle %0d",cycles);
    if (reference.toc_read_pending_rsp !== candidate.toc_read_pending_rsp) $fatal(1,"state toc_read_pending_rsp mismatch at cycle %0d",cycles);
    if (reference.toc_read_pending_session !== candidate.toc_read_pending_session) $fatal(1,"state toc_read_pending_session mismatch at cycle %0d",cycles);
    if (reference.spin_up_pending_rsp !== candidate.spin_up_pending_rsp) $fatal(1,"state spin_up_pending_rsp mismatch at cycle %0d",cycles);
    if (reference.spin_up_pending_session !== candidate.spin_up_pending_session) $fatal(1,"state spin_up_pending_session mismatch at cycle %0d",cycles);
    if (reference.goto_found_pending_rsp !== candidate.goto_found_pending_rsp) $fatal(1,"state goto_found_pending_rsp mismatch at cycle %0d",cycles);
    if (reference.scan_goto_pending !== candidate.scan_goto_pending) $fatal(1,"state scan_goto_pending mismatch at cycle %0d",cycles);
    if (reference.leadout_title_pending !== candidate.leadout_title_pending) $fatal(1,"state leadout_title_pending mismatch at cycle %0d",cycles);
    if (reference.leadout_seen !== candidate.leadout_seen) $fatal(1,"state leadout_seen mismatch at cycle %0d",cycles);
    if (reference.mode_pending_rsp !== candidate.mode_pending_rsp) $fatal(1,"state mode_pending_rsp mismatch at cycle %0d",cycles);
    if (reference.updabs !== candidate.updabs) $fatal(1,"state updabs mismatch at cycle %0d",cycles);
    if (reference.updabs_req !== candidate.updabs_req) $fatal(1,"state updabs_req mismatch at cycle %0d",cycles);
    if (reference.seek !== candidate.seek) $fatal(1,"state seek mismatch at cycle %0d",cycles);
    if (reference.sframes !== candidate.sframes) $fatal(1,"state sframes mismatch at cycle %0d",cycles);
    if (reference.sseconds !== candidate.sseconds) $fatal(1,"state sseconds mismatch at cycle %0d",cycles);
    if (reference.sminutes !== candidate.sminutes) $fatal(1,"state sminutes mismatch at cycle %0d",cycles);
    if (reference.goto_minutes !== candidate.goto_minutes) $fatal(1,"state goto_minutes mismatch at cycle %0d",cycles);
    if (reference.goto_seconds !== candidate.goto_seconds) $fatal(1,"state goto_seconds mismatch at cycle %0d",cycles);
    if (reference.seek_found_pending !== candidate.seek_found_pending) $fatal(1,"state seek_found_pending mismatch at cycle %0d",cycles);
    if (reference.gframes !== candidate.gframes) $fatal(1,"state gframes mismatch at cycle %0d",cycles);
    if (reference.fdata !== candidate.fdata) $fatal(1,"state fdata mismatch at cycle %0d",cycles);
    if (reference.fd !== candidate.fd) $fatal(1,"state fd mismatch at cycle %0d",cycles);
    if (reference.seek_count !== candidate.seek_count) $fatal(1,"state seek_count mismatch at cycle %0d",cycles);
    if (reference.taud_add !== candidate.taud_add) $fatal(1,"state taud_add mismatch at cycle %0d",cycles);
    if (reference.taud2_add !== candidate.taud2_add) $fatal(1,"state taud2_add mismatch at cycle %0d",cycles);
    if (reference.taud3_add !== candidate.taud3_add) $fatal(1,"state taud3_add mismatch at cycle %0d",cycles);
    if (reference.subtseconds !== candidate.subtseconds) $fatal(1,"state subtseconds mismatch at cycle %0d",cycles);
    if (reference.subtrseconds !== candidate.subtrseconds) $fatal(1,"state subtrseconds mismatch at cycle %0d",cycles);
    if (reference.last_ds !== candidate.last_ds) $fatal(1,"state last_ds mismatch at cycle %0d",cycles);
    if (reference.seek_delay !== candidate.seek_delay) $fatal(1,"state seek_delay mismatch at cycle %0d",cycles);
    if (reference.seek_delay_set !== candidate.seek_delay_set) $fatal(1,"state seek_delay_set mismatch at cycle %0d",cycles);
    if (reference.old_cd_ex !== candidate.old_cd_ex) $fatal(1,"state old_cd_ex mismatch at cycle %0d",cycles);
    if (reference.old_toc_ready !== candidate.old_toc_ready) $fatal(1,"state old_toc_ready mismatch at cycle %0d",cycles);
    if (reference.dsa_status_settle !== candidate.dsa_status_settle) $fatal(1,"state dsa_status_settle mismatch at cycle %0d",cycles);
    if (reference.stop_flush_ws !== candidate.stop_flush_ws) $fatal(1,"state stop_flush_ws mismatch at cycle %0d",cycles);
    if (reference.overflow !== candidate.overflow) $fatal(1,"state overflow mismatch at cycle %0d",cycles);
    if (reference.underflow !== candidate.underflow) $fatal(1,"state underflow mismatch at cycle %0d",cycles);
    if (reference.errflow !== candidate.errflow) $fatal(1,"state errflow mismatch at cycle %0d",cycles);
    if (reference.data_wait_pending !== candidate.data_wait_pending) $fatal(1,"state data_wait_pending mismatch at cycle %0d",cycles);
    if (reference.data_wait_cycles !== candidate.data_wait_cycles) $fatal(1,"state data_wait_cycles mismatch at cycle %0d",cycles);
    if (reference.unhandled !== candidate.unhandled) $fatal(1,"state unhandled mismatch at cycle %0d",cycles);
    if (reference.abplay !== candidate.abplay) $fatal(1,"state abplay mismatch at cycle %0d",cycles);
    if (reference.abseek !== candidate.abseek) $fatal(1,"state abseek mismatch at cycle %0d",cycles);
    if (reference.abaframes !== candidate.abaframes) $fatal(1,"state abaframes mismatch at cycle %0d",cycles);
    if (reference.abaseconds !== candidate.abaseconds) $fatal(1,"state abaseconds mismatch at cycle %0d",cycles);
    if (reference.abaminutes !== candidate.abaminutes) $fatal(1,"state abaminutes mismatch at cycle %0d",cycles);
    if (reference.abbframes !== candidate.abbframes) $fatal(1,"state abbframes mismatch at cycle %0d",cycles);
    if (reference.abbseconds !== candidate.abbseconds) $fatal(1,"state abbseconds mismatch at cycle %0d",cycles);
    if (reference.abbminutes !== candidate.abbminutes) $fatal(1,"state abbminutes mismatch at cycle %0d",cycles);
    if (reference.dsa_last_error !== candidate.dsa_last_error) $fatal(1,"state dsa_last_error mismatch at cycle %0d",cycles);
    if (reference.cues_addr !== candidate.cues_addr) $fatal(1,"state cues_addr mismatch at cycle %0d",cycles);
    if (reference.cuet_addr !== candidate.cuet_addr) $fatal(1,"state cuet_addr mismatch at cycle %0d",cycles);
    if (reference.cues_dinv !== candidate.cues_dinv) $fatal(1,"state cues_dinv mismatch at cycle %0d",cycles);
    if (reference.cuep_dinv !== candidate.cuep_dinv) $fatal(1,"state cuep_dinv mismatch at cycle %0d",cycles);
    if (reference.cuel_dinv !== candidate.cuel_dinv) $fatal(1,"state cuel_dinv mismatch at cycle %0d",cycles);
    if (reference.cuet_dinv !== candidate.cuet_dinv) $fatal(1,"state cuet_dinv mismatch at cycle %0d",cycles);
    if (reference.cues_wrr !== candidate.cues_wrr) $fatal(1,"state cues_wrr mismatch at cycle %0d",cycles);
    if (reference.cuep_wrr !== candidate.cuep_wrr) $fatal(1,"state cuep_wrr mismatch at cycle %0d",cycles);
    if (reference.cuel_wrr !== candidate.cuel_wrr) $fatal(1,"state cuel_wrr mismatch at cycle %0d",cycles);
    if (reference.cuet_wrr !== candidate.cuet_wrr) $fatal(1,"state cuet_wrr mismatch at cycle %0d",cycles);
    if (reference.cues_wrr_next !== candidate.cues_wrr_next) $fatal(1,"state cues_wrr_next mismatch at cycle %0d",cycles);
    if (reference.cuep_wrr_next !== candidate.cuep_wrr_next) $fatal(1,"state cuep_wrr_next mismatch at cycle %0d",cycles);
    if (reference.cuel_wrr_next !== candidate.cuel_wrr_next) $fatal(1,"state cuel_wrr_next mismatch at cycle %0d",cycles);
    if (reference.cuet_wrr_next !== candidate.cuet_wrr_next) $fatal(1,"state cuet_wrr_next mismatch at cycle %0d",cycles);
    if (reference.cue_tracks !== candidate.cue_tracks) $fatal(1,"state cue_tracks mismatch at cycle %0d",cycles);
    if (reference.aud_tracks !== candidate.aud_tracks) $fatal(1,"state aud_tracks mismatch at cycle %0d",cycles);
    if (reference.dat_tracks !== candidate.dat_tracks) $fatal(1,"state dat_tracks mismatch at cycle %0d",cycles);
    if (reference.dat_track !== candidate.dat_track) $fatal(1,"state dat_track mismatch at cycle %0d",cycles);
    if (reference.dsa_sess_count_toc !== candidate.dsa_sess_count_toc) $fatal(1,"state dsa_sess_count_toc mismatch at cycle %0d",cycles);
    if (reference.toc_ready !== candidate.toc_ready) $fatal(1,"state toc_ready mismatch at cycle %0d",cycles);
    if (reference.toc_done_pending !== candidate.toc_done_pending) $fatal(1,"state toc_done_pending mismatch at cycle %0d",cycles);
    if (reference.toc_session_idx !== candidate.toc_session_idx) $fatal(1,"state toc_session_idx mismatch at cycle %0d",cycles);
    if (reference.dsa_long_toc_session !== candidate.dsa_long_toc_session) $fatal(1,"state dsa_long_toc_session mismatch at cycle %0d",cycles);
    if (reference.cueptemp !== candidate.cueptemp) $fatal(1,"state cueptemp mismatch at cycle %0d",cycles);
    if (reference.cuestoptemp !== candidate.cuestoptemp) $fatal(1,"state cuestoptemp mismatch at cycle %0d",cycles);
    if (reference.tocsess1 !== candidate.tocsess1) $fatal(1,"state tocsess1 mismatch at cycle %0d",cycles);
    if (reference.pastcdbios !== candidate.pastcdbios) $fatal(1,"state pastcdbios mismatch at cycle %0d",cycles);
    if (reference.found_wait !== candidate.found_wait) $fatal(1,"state found_wait mismatch at cycle %0d",cycles);
    if (reference.found_wait2 !== candidate.found_wait2) $fatal(1,"state found_wait2 mismatch at cycle %0d",cycles);
    if (reference.cuelast !== candidate.cuelast) $fatal(1,"state cuelast mismatch at cycle %0d",cycles);
    if (reference.i2s1w !== candidate.i2s1w) $fatal(1,"state i2s1w mismatch at cycle %0d",cycles);
    if (reference.i2s2w !== candidate.i2s2w) $fatal(1,"state i2s2w mismatch at cycle %0d",cycles);
    if (reference.i2s3w !== candidate.i2s3w) $fatal(1,"state i2s3w mismatch at cycle %0d",cycles);
    if (reference.i2s4w !== candidate.i2s4w) $fatal(1,"state i2s4w mismatch at cycle %0d",cycles);
    for (check_i=0;check_i<=11;check_i=check_i+1) if (reference.butch_reg[check_i] !== candidate.butch_reg[check_i]) $fatal(1,"array butch_reg[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=5;check_i=check_i+1) if (reference.ds_resp[check_i] !== candidate.ds_resp[check_i]) $fatal(1,"array ds_resp[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=11;check_i=check_i+1) if (reference.subcoder[check_i] !== candidate.subcoder[check_i]) $fatal(1,"array subcoder[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=11;check_i=check_i+1) if (reference.subcodes[check_i] !== candidate.subcodes[check_i]) $fatal(1,"array subcodes[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=11;check_i=check_i+1) if (reference.subcodet[check_i] !== candidate.subcodet[check_i]) $fatal(1,"array subcodet[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=11;check_i=check_i+1) if (reference.subcodeu[check_i] !== candidate.subcodeu[check_i]) $fatal(1,"array subcodeu[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=11;check_i=check_i+1) if (reference.subcodev[check_i] !== candidate.subcodev[check_i]) $fatal(1,"array subcodev[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=11;check_i=check_i+1) if (reference.subcodew[check_i] !== candidate.subcodew[check_i]) $fatal(1,"array subcodew[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=15;check_i=check_i+1) if (reference.i2s_fifo[check_i] !== candidate.i2s_fifo[check_i]) $fatal(1,"array i2s_fifo[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=3;check_i=check_i+1) if (reference.fifo[check_i] !== candidate.fifo[check_i]) $fatal(1,"array fifo[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=99;check_i=check_i+1) if (reference.dsa_sess_first_track[check_i] !== candidate.dsa_sess_first_track[check_i]) $fatal(1,"array dsa_sess_first_track[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=99;check_i=check_i+1) if (reference.dsa_sess_last_track[check_i] !== candidate.dsa_sess_last_track[check_i]) $fatal(1,"array dsa_sess_last_track[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=99;check_i=check_i+1) if (reference.dsa_sess_leadout[check_i] !== candidate.dsa_sess_leadout[check_i]) $fatal(1,"array dsa_sess_leadout[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=99;check_i=check_i+1) if (reference.dsa_sess_valid[check_i] !== candidate.dsa_sess_valid[check_i]) $fatal(1,"array dsa_sess_valid[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=1;check_i=check_i+1) if (reference.cuestop[check_i] !== candidate.cuestop[check_i]) $fatal(1,"array cuestop[%0d] mismatch at cycle %0d",check_i,cycles);
    for (check_i=0;check_i<=99;check_i=check_i+1) if (reference.bcd[check_i] !== candidate.bcd[check_i]) $fatal(1,"array bcd[%0d] mismatch at cycle %0d",check_i,cycles);
  end
  task idle(input integer n);
    begin repeat(n) @(negedge sys_clk); end
  endtask
  task bus_idle;
    begin
      cart_ce_n=1; ewe0l=1; ewe2l=1; eoe0l=1; eoe1l=1; ain=24'h000000;
    end
  endtask
  task reset_core;
    begin
      @(negedge sys_clk); bus_idle(); resetl=0; toc_wr=0; toc_done=0;
      idle(8); resetl=1; idle(8);
    end
  endtask
  task toc_word(input [9:0] addr, input [15:0] value);
    begin
      @(negedge sys_clk); toc_addr=addr; toc_data=value; toc_wr=1;
      @(negedge sys_clk); toc_wr=0;
    end
  endtask
  task load_sessions;
    begin
      toc_word(0,16'h0000);
      for (track=1;track<=100;track=track+1) begin
        toc_word(track*8+0,16'h0000);
        toc_word(track*8+1,16'h0000);
        toc_word(track*8+2,16'h0100);
        toc_word(track*8+3,16'h0000);
        toc_word(track*8+4,(track-1)<<9);
        toc_word(track*8+5,16'h0000);
        toc_word(track*8+6,16'h0001);
        toc_word(track*8+7,16'h0100);
      end
      @(negedge sys_clk); toc_done=1;
      idle(1); toc_done=0; idle(12);
      if (reference.toc_ready !== 1'b1 || reference.dsa_sess_valid[99] !== 1'b1)
        $fatal(1,"TOC setup did not initialize the intended valid-session scenario");
    end
  endtask
  task command(input [7:0] opcode, input [7:0] param, input integer held_cycles);
    begin
      @(negedge sys_clk); ain=24'hDFFF0A; din={16'h0,opcode,param};
      cart_ce_n=0; ewe0l=0; ewe2l=1; eoe0l=1; eoe1l=1;
      idle(held_cycles); bus_idle(); idle(1); commands=commands+1;
    end
  endtask
  task read_register(input [23:0] address, input integer held_cycles);
    begin
      @(negedge sys_clk); ain=address; cart_ce_n=0;
      ewe0l=1; ewe2l=1; eoe0l=0; eoe1l=1;
      idle(held_cycles); bus_idle(); idle(1);
    end
  endtask
  initial begin
    params[0]=0; params[1]=1; params[2]=2; params[3]=63; params[4]=98;
    params[5]=99; params[6]=100; params[7]=127; params[8]=128; params[9]=255;
    cd_en=1; cd_latency_en=0; audwaitl=1; aud_cbusy=0; cd_valid=1; eeprom_din=1;
    for (scenario=0;scenario<3;scenario=scenario+1) begin
      cd_ex=(scenario!=0); force_music_cd=0;
      reset_core();
      // Reinitialize TOC through its real input port, not hierarchical deposits.
      toc_word(0,16'h0000);
      if (scenario==2) begin
        load_sessions();
        command(8'h03,8'h00,1);
        if (reference.ds_resp_size !== 3'd5 || reference.ds_resp[0] !== 32'h2001 ||
            reference.ds_resp[4] !== 32'h2400)
          $fatal(1,"Read TOC expected response missing; test would be vacuous");
        command(8'h03,8'd100,1);
        if (reference.ds_resp[0] !== 32'h0429)
          $fatal(1,"Out-of-range session expected error missing");
      end
      for (op=0;op<256;op=op+1) begin
        for (k=0;k<10;k=k+1) begin
          command(op[7:0],params[k],1+(k%4));
          read_register(24'hDFFF00,1);
          read_register(24'hDFFF0A,1);
          read_register(24'hDFFF04,1);
        end
      end
    end
    // Pending response cancellation and reset, then full TOC completion.
    reset_core(); toc_word(0,16'h0000); cd_ex=1;
    command(8'h03,8'h63,2); command(8'h02,0,1); reset_core();
    load_sessions();
    command(8'h14,8'h63,1); idle(300);
    repeat(8) read_register(24'hDFFF0A,1);
    force_music_cd=1;
    command(8'h03,8'h01,1); command(8'h14,8'h00,1); idle(300);
    force_music_cd=0;
    // Read-ending/command-write overlap exercises source-order priority after case.
    @(negedge sys_clk); ain=24'hDFFF0A; cart_ce_n=0; eoe0l=0; ewe0l=1;
    idle(1); eoe0l=1; ewe0l=0; din=32'h00000300;
    idle(1); bus_idle(); idle(4);
    // Assert reset with an active write to preserve original reset/write ordering.
    @(negedge sys_clk); resetl=0; ain=24'hDFFF0A; din=32'h00001463;
    cart_ce_n=0; ewe0l=0; idle(2); bus_idle(); resetl=1; idle(12);
    // Legal bus transactions plus arbitrary opcode/parameter combinations.
    for (step=0;step<1024;step=step+1) begin
      random_word=$random(random_seed);
      command(random_word[15:8],random_word[7:0],1+(random_word[17:16]));
      if ((step&7)==0) read_register(24'hDFFF0A,1);
      if ((step&31)==0) read_register(24'hDFFF04,1);
    end
    idle(40);
    $display("PASS whole-Butch differential: %0d commands, %0d clocks, 3 media/TOC contexts; all selected state and outputs equal every clock",commands,cycles);
    $finish;
  end
  initial begin #20000000; $fatal(1,"test timeout"); end
endmodule

// Test-only behavioral equivalent for the used single-port RAM interface.
// bram.vhd requests registered address, unregistered q, NEW_DATA and zero power-up.
// Both DUTs use the same model; this does not validate vendor primitive timing.
module spram #(parameter addr_width=8, data_width=8)
 (input clock,input [addr_width-1:0] address,input [data_width-1:0] data,
  input wren,output [data_width-1:0] q);
  reg [data_width-1:0] memory[0:(1<<addr_width)-1];
  reg [addr_width-1:0] read_address=0;
  integer i;
  initial for(i=0;i<(1<<addr_width);i=i+1) memory[i]=0;
  always @(posedge clock) begin
    read_address <= address;
    if(wren) memory[address] <= data;
  end
  assign q=memory[read_address];
endmodule
