/*
 * Copyright (c) 2024 Tiny Tapeout LTD
 * SPDX-License-Identifier: Apache-2.0
 * OIIA Spinning Cat (ooo iiii iiii aaa) - Compact 1-Tile VGA + Audio
 */

`default_nettype none

module tt_um_vga_oilybikechain_oooiiiiiiiiaaa (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when powered
    input  wire       clk,      // 25.175 MHz VGA clock
    input  wire       rst_n     // reset_n - low to reset
);

  // VGA signals
  wire hsync;
  wire vsync;
  reg [1:0] R;
  reg [1:0] G;
  reg [1:0] B;
  wire video_active;
  wire [9:0] pix_x;
  wire [9:0] pix_y;

  // Controls
  wire cfg_nonstop = ui_in[0];
  wire cfg_rave    = ui_in[1];
  wire cfg_mute    = ui_in[2];

  // TinyVGA PMOD
  assign uo_out  = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};

  // Audio output on uio_out[7]
  reg audio_out;
  assign uio_out = {audio_out, 7'b0000000};
  assign uio_oe  = 8'b10000000;

  wire _unused_ok = &{ena, ui_in[7:3], uio_in};

  hvsync_generator vga_sync_gen (
      .clk(clk),
      .reset(~rst_n),
      .hsync(hsync),
      .vsync(vsync),
      .display_on(video_active),
      .hpos(pix_x),
      .vpos(pix_y)
  );

  // ---------------------------------------------------------------------------
  // 1. O-I-I-A-I Rhythm Sequencer (~135 BPM, 7 VGA frames per step)
  // ---------------------------------------------------------------------------
  reg [2:0] step_div;
  reg [4:0] seq_step;
  reg [2:0] spin_frame;
  reg [2:0] rave_tick;

  // 2-bit syllable: 0=REST, 1=O(F3), 2=I(C5), 3=A(A4)
  reg [1:0] syllable;
  always @(*) begin
    case (seq_step)
      5'd8, 5'd14, 5'd20:                      syllable = 2'd1; // O
      5'd9, 5'd10, 5'd12,
      5'd15, 5'd16, 5'd17, 5'd19, 5'd21, 5'd23: syllable = 2'd2; // I
      5'd11, 5'd18, 5'd22:                      syllable = 2'd3; // A
      default: begin
        if (cfg_nonstop) begin
          case (seq_step[2:0])
            3'd0:                   syllable = 2'd1; // O
            3'd3, 3'd6:             syllable = 2'd3; // A
            default:                syllable = 2'd2; // I
          endcase
        end else begin
          syllable = 2'd0; // Idle stare
        end
      end
    endcase
  end

  wire is_spinning = cfg_nonstop || (seq_step[4] ^ seq_step[3]); // steps 8..23

  always @(posedge clk) begin
    if (~rst_n) begin
      step_div   <= 3'd0;
      seq_step   <= 5'd0;
      spin_frame <= 3'd0;
      rave_tick  <= 3'd0;
    end else if (pix_x == 10'd0 && pix_y == 10'd0) begin
      if (step_div == 3'd6) begin
        step_div  <= 3'd0;
        seq_step  <= seq_step + 5'd1;
        rave_tick <= rave_tick + 3'd1;
      end else begin
        step_div <= step_div + 3'd1;
      end

      spin_frame <= is_spinning ? (spin_frame + 3'd1) : 3'd0;
    end
  end

  // ---------------------------------------------------------------------------
  // 2. Compact 7-Bit Chiptune Audio Generator (24.58 kHz prescaled tick)
  // ---------------------------------------------------------------------------
  reg [9:0] prescale;
  reg [6:0] tone_cnt;
  reg [6:0] tone_period;

  always @(*) begin
    case (syllable)
      2'd1:    tone_period = 7'd70; // F3 (~175 Hz) "O"
      2'd2:    tone_period = 7'd23; // C5 (~534 Hz) "I"
      2'd3:    tone_period = 7'd28; // A4 (~439 Hz) "A"
      default: tone_period = 7'd0;
    endcase
  end

  always @(posedge clk) begin
    if (~rst_n || cfg_mute || tone_period == 7'd0) begin
      prescale  <= 10'd0;
      tone_cnt  <= 7'd0;
      audio_out <= 1'b0;
    end else begin
      prescale <= prescale + 10'd1;
      if (prescale == 10'd0) begin
        if (tone_cnt >= tone_period) begin
          tone_cnt  <= 7'd0;
          audio_out <= ~audio_out;
        end else begin
          tone_cnt <= tone_cnt + 7'd1;
        end
      end
    end
  end

  // ---------------------------------------------------------------------------
  // 3. Power-of-2 Cat Box (256x192 centered: X=192..447, Y=128..319)
  // ---------------------------------------------------------------------------
  wire bounce = (syllable != 2'd0) && !step_div[2];
  wire [9:0] y_bounced = pix_y + {5'd0, bounce, 4'd0}; // +16px bounce on beat

  wire in_cat_x = (pix_x[9:6] >= 4'd3) && (pix_x[9:6] <= 4'd6);
  wire in_cat_y = (y_bounced[9:6] >= 4'd2) && (y_bounced[9:6] <= 4'd4);
  wire in_cat   = in_cat_x && in_cat_y;

  wire [3:0] sprite_x = {pix_x[7:6] - 2'd3, pix_x[5:4]};
  wire [3:0] sprite_y = {y_bounced[7:6] - 2'd2, y_bounced[5:4]};

  wire [1:0] cat_px;
  oiia_cat_rom cat_rom_inst (
      .frame(spin_frame),
      .x(sprite_x),
      .y(sprite_y),
      .pixel(cat_px)
  );

  // ---------------------------------------------------------------------------
  // 4. Shared 32x32 Grid "O I I A I" Top Banner (pix_y: 32..63)
  // ---------------------------------------------------------------------------
  wire in_banner_row = (pix_y[9:5] == 5'd1) && (pix_x[9] == 1'b0) && (pix_x[5] == 1'b1);
  wire [2:0] letter_slot = pix_x[8:6]; // Slots 2, 3, 4, 5, 6 -> X = 160, 224, 288, 352, 416
  wire [4:0] lx = pix_x[4:0];
  wire [4:0] ly = pix_y[4:0];

  wire stroke_edge_x = (lx[4:3] == 2'd0) || (lx[4:3] == 2'd3);
  wire stroke_mid_x  = (lx[4:2] == 3'd3) || (lx[4:2] == 3'd4);
  wire stroke_top_y  = (ly[4:3] == 2'd0);
  wire stroke_bot_y  = (ly[4:3] == 2'd3);
  wire stroke_mid_y  = (ly[4:3] == 2'd2);

  reg any_letter;
  reg lit_letter;
  always @(*) begin
    any_letter = 1'b0;
    lit_letter = 1'b0;
    if (in_banner_row) begin
      case (letter_slot)
        3'd2: begin // "O"
          any_letter = stroke_edge_x || stroke_top_y || stroke_bot_y;
          lit_letter = (syllable == 2'd1);
        end
        3'd3, 3'd4, 3'd6: begin // "I"
          any_letter = stroke_top_y || stroke_bot_y || stroke_mid_x;
          lit_letter = (syllable == 2'd2);
        end
        3'd5: begin // "A"
          any_letter = stroke_edge_x || stroke_top_y || stroke_mid_y;
          lit_letter = (syllable == 2'd3);
        end
        default: begin
          any_letter = 1'b0;
          lit_letter = 1'b0;
        end
      endcase
    end
  end

  // ---------------------------------------------------------------------------
  // 5. RGB Pixel Compositor
  // ---------------------------------------------------------------------------
  wire [2:0] rave_hue = pix_x[7:5] ^ pix_y[7:5] ^ rave_tick;

  always @(posedge clk) begin
    if (~rst_n || !video_active) begin
      R <= 2'b00;
      G <= 2'b00;
      B <= 2'b00;
    end else if (in_cat && (cat_px != 2'b00)) begin
      case (cat_px)
        2'b01:   begin R <= 2'b01; G <= 2'b01; B <= 2'b01; end // Dark tabby fur
        2'b10:   begin R <= 2'b11; G <= 2'b11; B <= 2'b11; end // White fur
        default: begin R <= 2'b11; G <= 2'b01; B <= 2'b10; end // Pink nose/ears
      endcase
    end else if (any_letter) begin
      if (lit_letter) begin
        R <= 2'b11; G <= 2'b11; B <= 2'b00; // Yellow highlight
      end else begin
        R <= 2'b01; G <= 2'b01; B <= 2'b01; // Dim gray
      end
    end else if (is_spinning || cfg_rave) begin
      R <= rave_hue[0] ? 2'b11 : 2'b00;
      G <= rave_hue[1] ? 2'b11 : 2'b00;
      B <= rave_hue[2] ? 2'b11 : 2'b01;
    end else begin
      R <= 2'b00;
      G <= 2'b10;
      B <= 2'b01; // Green screen backdrop
    end
  end

endmodule

// -----------------------------------------------------------------------------
// Symmetry-Folded 1D 32-bit ROM: 5 unique frames x 12 rows = 60 entries
// Frames 5, 6, 7 mirror frames 3, 2, 1 horizontally to save 50% ROM gates
// -----------------------------------------------------------------------------
module oiia_cat_rom (
    input  wire [2:0] frame,
    input  wire [3:0] x,
    input  wire [3:0] y,
    output wire [1:0] pixel
);

  reg [31:0] rom [0:59];

  wire mirror_x = (frame > 3'd4);
  wire [2:0] base_frame = mirror_x ? (3'd0 - frame) : frame; // 5->3, 6->2, 7->1
  wire [3:0] eff_x = mirror_x ? ~x : x;

  // addr = base_frame * 12 + y (shift-add, no multiplier)
  wire [5:0] addr = {base_frame, 3'b000} + {1'b0, base_frame, 2'b00} + {2'b00, y};
  wire [31:0] row_data = rom[addr];
  wire [4:0] bit_offset = {~eff_x, 1'b0};

  assign pixel = row_data[bit_offset +: 2];

  initial begin
    // Frame 0: Front View (0 deg)
    rom[0]  = 32'b00_00_01_00_00_00_00_00_00_00_00_00_00_01_00_00;
    rom[1]  = 32'b00_01_11_01_01_01_01_01_01_01_01_01_01_11_01_00;
    rom[2]  = 32'b00_01_01_01_01_01_01_10_10_01_01_01_01_01_01_00;
    rom[3]  = 32'b01_01_01_10_10_01_01_10_10_01_01_10_10_01_01_01;
    rom[4]  = 32'b01_01_01_10_01_01_10_10_10_10_01_01_10_01_01_01;
    rom[5]  = 32'b00_01_01_01_10_10_10_11_11_10_10_10_01_01_01_00;
    rom[6]  = 32'b00_00_01_01_01_10_10_10_10_10_10_01_01_01_00_00;
    rom[7]  = 32'b00_01_01_01_01_10_10_10_10_10_10_01_01_01_01_00;
    rom[8]  = 32'b01_01_01_01_01_10_10_10_10_10_10_01_01_01_01_01;
    rom[9]  = 32'b01_01_01_01_10_10_01_10_10_01_10_10_01_01_01_01;
    rom[10] = 32'b00_01_01_10_10_10_01_00_00_01_10_10_10_01_01_00;
    rom[11] = 32'b00_00_00_10_10_10_00_00_00_00_10_10_10_00_00_00;

    // Frame 1: Front-Right 3/4 (45 deg) [also mirrored for Frame 7: 315 deg]
    rom[12] = 32'b00_00_00_01_00_00_00_00_00_00_00_00_00_01_00_00;
    rom[13] = 32'b00_00_01_11_01_01_01_01_01_01_01_01_01_11_01_00;
    rom[14] = 32'b00_00_01_01_01_01_01_01_01_10_10_01_01_01_01_00;
    rom[15] = 32'b00_01_01_01_01_10_10_01_01_10_10_01_10_10_01_01;
    rom[16] = 32'b00_01_01_01_01_10_01_01_10_10_10_10_01_10_01_01;
    rom[17] = 32'b00_00_01_01_01_01_10_10_10_11_11_10_10_10_01_00;
    rom[18] = 32'b00_00_01_01_01_01_01_10_10_10_10_10_01_01_00_00;
    rom[19] = 32'b01_01_01_01_01_01_01_10_10_10_10_10_01_01_01_00;
    rom[20] = 32'b01_01_01_01_01_01_01_10_10_10_10_10_01_01_01_01;
    rom[21] = 32'b00_01_01_01_01_01_10_10_01_10_10_01_10_10_01_00;
    rom[22] = 32'b00_00_01_01_01_10_10_10_01_00_01_10_10_10_00_00;
    rom[23] = 32'b00_00_00_00_00_10_10_10_00_00_00_10_10_10_00_00;

    // Frame 2: Right Profile (90 deg) [also mirrored for Frame 6: 270 deg]
    rom[24] = 32'b00_00_00_00_00_00_00_01_01_00_00_00_00_00_00_00;
    rom[25] = 32'b00_00_00_00_00_00_01_11_01_01_01_00_00_00_00_00;
    rom[26] = 32'b00_00_00_00_00_01_01_01_01_01_01_01_00_00_00_00;
    rom[27] = 32'b00_00_00_00_01_01_01_01_01_01_10_01_01_01_00_00;
    rom[28] = 32'b00_00_00_00_01_01_01_01_01_01_01_10_10_10_11_00;
    rom[29] = 32'b01_10_00_00_01_01_01_01_01_01_10_10_10_10_00_00;
    rom[30] = 32'b01_01_00_00_00_01_01_01_01_01_10_10_10_00_00_00;
    rom[31] = 32'b01_01_00_01_01_01_01_01_01_01_10_10_10_10_00_00;
    rom[32] = 32'b01_01_01_01_01_01_01_01_01_01_10_10_10_10_00_00;
    rom[33] = 32'b00_01_01_01_01_01_01_01_01_10_10_10_00_00_00_00;
    rom[34] = 32'b00_00_01_01_10_10_01_01_10_10_10_10_00_00_00_00;
    rom[35] = 32'b00_00_00_00_10_10_00_00_00_10_10_10_00_00_00_00;

    // Frame 3: Back-Right 3/4 (135 deg) [also mirrored for Frame 5: 225 deg]
    rom[36] = 32'b00_00_00_01_00_00_00_00_00_00_00_00_01_00_00_00;
    rom[37] = 32'b00_00_01_01_01_01_01_01_01_01_01_01_01_01_00_00;
    rom[38] = 32'b00_01_01_01_01_01_01_01_01_01_01_01_01_01_01_00;
    rom[39] = 32'b00_01_01_01_01_01_01_01_01_01_01_01_01_01_01_00;
    rom[40] = 32'b00_00_01_01_01_01_01_01_01_01_01_01_01_01_00_00;
    rom[41] = 32'b01_10_00_01_01_01_01_01_01_01_01_01_01_00_00_00;
    rom[42] = 32'b01_01_00_01_01_01_01_01_01_01_01_01_01_01_00_00;
    rom[43] = 32'b01_01_01_01_01_01_01_01_01_01_01_01_01_01_00_00;
    rom[44] = 32'b00_01_01_01_01_01_01_01_01_01_01_01_01_01_01_00;
    rom[45] = 32'b00_00_01_01_01_01_01_01_01_01_01_01_01_01_00_00;
    rom[46] = 32'b00_00_00_01_01_10_10_01_01_01_10_10_01_00_00_00;
    rom[47] = 32'b00_00_00_00_00_10_10_00_00_00_10_10_00_00_00_00;

    // Frame 4: Back View (180 deg)
    rom[48] = 32'b00_00_01_00_00_00_00_00_00_00_00_00_00_01_00_00;
    rom[49] = 32'b00_01_01_01_01_01_01_01_01_01_01_01_01_01_01_00;
    rom[50] = 32'b00_01_01_01_01_01_01_01_01_01_01_01_01_01_01_00;
    rom[51] = 32'b01_01_01_01_01_01_01_01_01_01_01_01_01_01_01_01;
    rom[52] = 32'b01_01_01_01_01_01_01_01_01_01_01_01_01_01_01_01;
    rom[53] = 32'b00_01_01_01_01_01_01_10_10_01_01_01_01_01_01_00;
    rom[54] = 32'b00_00_01_01_01_01_01_10_10_01_01_01_01_01_00_00;
    rom[55] = 32'b00_01_01_01_01_01_01_01_01_01_01_01_01_01_01_00;
    rom[56] = 32'b01_01_01_01_01_01_01_01_01_01_01_01_01_01_01_01;
    rom[57] = 32'b01_01_01_01_01_01_01_01_01_01_01_01_01_01_01_01;
    rom[58] = 32'b00_01_01_10_10_01_01_00_00_01_01_10_10_01_01_00;
    rom[59] = 32'b00_00_00_10_10_00_00_00_00_00_00_10_10_00_00_00;
  end

endmodule
