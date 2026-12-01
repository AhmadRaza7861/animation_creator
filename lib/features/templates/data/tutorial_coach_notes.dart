/// Pedagogical metadata attached to each tutorial lesson in Animation Academy.
class TutorialCoachNote {
  final String animatorsTip;
  final List<String> recommendedTools;
  final List<int> keyFrameNumbers;

  const TutorialCoachNote({
    required this.animatorsTip,
    required this.recommendedTools,
    required this.keyFrameNumbers,
  });
}

const Map<String, TutorialCoachNote> kTutorialCoachNotes = <String, TutorialCoachNote>{
  // 1. Animation Basics
  'bouncing_ball': TutorialCoachNote(
    animatorsTip: 'Cluster more frames near the top apex so gravity feels real, then stretch only 1 frame before and after the flat ground squash.',
    recommendedTools: ['Onion Skin', 'Shapes (Circle)', 'Fill Bucket'],
    keyFrameNumbers: [1, 6, 7, 10],
  ),
  'pendulum_swing': TutorialCoachNote(
    animatorsTip: 'Keep the string length locked along the blue arc guide and bunch frames tightly at both ends for smooth ease-in and ease-out.',
    recommendedTools: ['Onion Skin', 'Ruler & Shapes', 'Straight Line'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'shape_morphing': TutorialCoachNote(
    animatorsTip: 'Push corners outward cleanly while pulling straight edges inward so total shape volume stays balanced mid-morph.',
    recommendedTools: ['Onion Skin', 'Auto Between', 'Fill Bucket'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'spinning_star': TutorialCoachNote(
    animatorsTip: 'Keep every outer point touching the guide circle; consistent center registration prevents distracting wobble.',
    recommendedTools: ['Onion Skin', 'Ruler Circle', 'Brush'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'wave_motion': TutorialCoachNote(
    animatorsTip: 'Track each wave crest moving steadily left-to-right at constant horizontal speed across the baseline.',
    recommendedTools: ['Onion Skin', 'Smooth Pen', 'Grid'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'slow_in_slow_out': TutorialCoachNote(
    animatorsTip: 'Compare the tick marks: tiny spacing at start and stop creates smooth acceleration and a polished center whip.',
    recommendedTools: ['Onion Skin', 'Timing Ticks', 'Shapes'],
    keyFrameNumbers: [1, 4, 8, 12, 16],
  ),
  'arcs_thrown_ball': TutorialCoachNote(
    animatorsTip: 'Natural motion curves along arcs, never sharp straight triangles. Follow the dotted parabola and squash at impact.',
    recommendedTools: ['Onion Skin', 'Guide Layer', 'Circle Tool'],
    keyFrameNumbers: [1, 6, 11, 16],
  ),
  'fire_flicker': TutorialCoachNote(
    animatorsTip: 'Pass S-shaped wave bulges upward along both sides of the flame while pinching off a spark near the tip.',
    recommendedTools: ['Onion Skin', 'Brush', 'Smudge / Glow'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'eye_blink': TutorialCoachNote(
    animatorsTip: 'Make the close snap fast (1–2 frames), hold shut for 1 frame, then open slightly slower with a gentle brow recovery.',
    recommendedTools: ['Onion Skin', 'Fine Pen', 'Layers'],
    keyFrameNumbers: [1, 5, 7, 10],
  ),
  'mouth_shapes': TutorialCoachNote(
    animatorsTip: 'Jump crisply between open vowel shapes (A/O) and closed consonants (M) so dialogue reads clearly even at 12 FPS.',
    recommendedTools: ['Layers', 'Audio Track', 'Fill Bucket'],
    keyFrameNumbers: [1, 4, 8, 12],
  ),
  'hand_wave': TutorialCoachNote(
    animatorsTip: 'Let the forearm lead first while the palm and fingertips drag a frame behind on each reversal.',
    recommendedTools: ['Onion Skin', 'Sketch Pencil', 'Lasso'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'hair_in_wind': TutorialCoachNote(
    animatorsTip: 'Anchor the roots firmly at the scalp; push wave crests from root toward the tips so strands overlap naturally.',
    recommendedTools: ['Onion Skin', 'Smooth Brush', 'Layers'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),

  // 2. The 12 Principles
  'squash_and_stretch': TutorialCoachNote(
    animatorsTip: 'When height squashes by half, widen horizontally so the character never looks like it lost mass.',
    recommendedTools: ['Onion Skin', 'Circle / Ellipse', 'Fill Bucket'],
    keyFrameNumbers: [1, 5, 8, 12],
  ),
  'anticipation': TutorialCoachNote(
    animatorsTip: 'Wind up in the opposite direction first—readers feel how explosive a jump is from how low the character crouches.',
    recommendedTools: ['Onion Skin', 'Guide Layer', 'Pencil'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'staging': TutorialCoachNote(
    animatorsTip: 'Leave clean negative space around your hero action and check that the silhouette reads cleanly even in black.',
    recommendedTools: ['Ruler Grid', 'Layers', 'Fill Bucket'],
    keyFrameNumbers: [1, 6, 11, 15],
  ),
  'straight_ahead_pose_to_pose': TutorialCoachNote(
    animatorsTip: 'Use Pose-to-Pose for controlled action beats, then layer Straight Ahead fluid motion for magic, smoke, and cloth.',
    recommendedTools: ['Auto Between', 'Onion Skin', 'Layers'],
    keyFrameNumbers: [1, 6, 11, 16],
  ),
  'follow_through_tail': TutorialCoachNote(
    animatorsTip: 'Keep the body ahead of the tail curve: when the body brakes, the tail tip keeps sweeping forward before catching up.',
    recommendedTools: ['Onion Skin', 'Smooth Brush', 'Auto Between'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'secondary_action': TutorialCoachNote(
    animatorsTip: 'Secondary motion (bouncing hat, dangling scarf, blinking eyes) supports the main walk without stealing focus.',
    recommendedTools: ['Layers', 'Onion Skin', 'Select Tool'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'timing_is_weight': TutorialCoachNote(
    animatorsTip: 'Same path, different spacing: a heavy iron ball drops fast and lands dead; a balloon floats and lingers at the top.',
    recommendedTools: ['Onion Skin', 'Guide Layer', 'Circle Tool'],
    keyFrameNumbers: [1, 6, 10, 14],
  ),
  'exaggeration': TutorialCoachNote(
    animatorsTip: 'Push your extreme pose 20% further than feels safe—if a shock or stretch reads well in thumbnail, it pops on playback.',
    recommendedTools: ['Onion Skin', 'Smudge', 'Brush'],
    keyFrameNumbers: [1, 4, 8, 13],
  ),
  'solid_drawing': TutorialCoachNote(
    animatorsTip: 'Draw simple wraparound contour lines across spheres and boxes so characters feel 3D even as they turn.',
    recommendedTools: ['Fine Pencil', 'Ruler', 'Onion Skin'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'appeal': TutorialCoachNote(
    animatorsTip: 'Combine playful shape contrast—big soft curves paired with crisp accents—and keep facial landmarks expressive.',
    recommendedTools: ['Brush', 'Color Picker', 'Fill Bucket'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),

  // 3. Character & Motion
  'walk_cycle': TutorialCoachNote(
    animatorsTip: 'Nail the 4 classic poses first: Contact, Down (lowest head), Passing (highest leg cross), and High Point.',
    recommendedTools: ['Onion Skin', 'Layers', 'Copy Frame'],
    keyFrameNumbers: [1, 3, 5, 9, 11, 13],
  ),
  'run_cycle': TutorialCoachNote(
    animatorsTip: 'Lean the spine forward ~25 degrees and ensure both feet leave the ground on airborne frames for true sprint energy.',
    recommendedTools: ['Onion Skin', 'Pencil', 'Layers'],
    keyFrameNumbers: [1, 4, 7, 10],
  ),
  'character_jump': TutorialCoachNote(
    animatorsTip: 'Separate the jump into 4 beats: deep anticipation crouch, upward stretch launch, weightless apex hang, and knee-bend absorb.',
    recommendedTools: ['Onion Skin', 'Auto Between', 'Guide Layer'],
    keyFrameNumbers: [1, 4, 9, 14, 17],
  ),
  'sneak_walk': TutorialCoachNote(
    animatorsTip: 'Hold the raised foot high for extra frames before placing the toe gently—contrast in pacing creates comic stealth.',
    recommendedTools: ['Onion Skin', 'Pencil', 'Layers'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'ball_with_legs': TutorialCoachNote(
    animatorsTip: 'A favorite beginner test! Focus on weight shifting over the planted foot while keeping the body tilted into each stride.',
    recommendedTools: ['Onion Skin', 'Ellipse Tool', 'Brush'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'head_turn_3d': TutorialCoachNote(
    animatorsTip: 'Slightly curve the eye-line downward mid-turn to give the head believable 3D roundness instead of flat sliding.',
    recommendedTools: ['Onion Skin', 'Fine Pen', 'Guide Lines'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),

  // 4. Animals & Creatures
  'cat_walk': TutorialCoachNote(
    animatorsTip: 'Front and back paws hit the floor out of phase (1-2-3-4 beat) while the spine dips slightly and the tail flows behind.',
    recommendedTools: ['Onion Skin', 'Layers', 'Smooth Pen'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'hopping_bunny': TutorialCoachNote(
    animatorsTip: 'Let the long ears lag behind every jump peak and overshoot downward when the bunny lands on the ground.',
    recommendedTools: ['Onion Skin', 'Ellipse Tool', 'Fill Bucket'],
    keyFrameNumbers: [1, 4, 8, 12, 15],
  ),
  'swimming_fish': TutorialCoachNote(
    animatorsTip: 'Keep the head steady enough to aim forward while sending larger S-waves down the torso toward the tail fin.',
    recommendedTools: ['Onion Skin', 'Smooth Brush', 'Auto Between'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'butterfly_flutter': TutorialCoachNote(
    animatorsTip: 'Slight body lift happens right after each downward wing beat; keep wing foreshortening symmetrical.',
    recommendedTools: ['Mirror Ruler', 'Onion Skin', 'Color Picker'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'dog_tail_wag': TutorialCoachNote(
    animatorsTip: 'Sweep the tail faster through the center of the arc and ease gently at both ends, paired with happy ear bounce.',
    recommendedTools: ['Onion Skin', 'Brush', 'Fill Bucket'],
    keyFrameNumbers: [1, 4, 7, 10],
  ),
  'frog_leap': TutorialCoachNote(
    animatorsTip: 'Stretch the hind legs completely straight right after push-off, then tuck them forward before touching the next lily pad.',
    recommendedTools: ['Onion Skin', 'Guide Layer', 'Fill Bucket'],
    keyFrameNumbers: [1, 4, 9, 14, 17],
  ),

  // 5. Expressions & Acting
  'surprise_take': TutorialCoachNote(
    animatorsTip: 'Drop slightly in anticipation for 1 frame, then pop upward with oversized eyes and jaw before settling into a tight blink.',
    recommendedTools: ['Onion Skin', 'Circle Tool', 'Layers'],
    keyFrameNumbers: [1, 4, 6, 12],
  ),
  'laugh_cycle': TutorialCoachNote(
    animatorsTip: 'Bounce the shoulders and jaw together on a brisk 2-beat rhythm; upturned crescent eyes sell authentic joy.',
    recommendedTools: ['Onion Skin', 'Brush', 'Audio Voice'],
    keyFrameNumbers: [1, 4, 8, 11],
  ),
  'angry_steam': TutorialCoachNote(
    animatorsTip: 'Alternate tiny 2px left-right head tremors on consecutive frames to make rage visibly vibrate, then puff rounded steam.',
    recommendedTools: ['Onion Skin', 'Select Nudge', 'Layers'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'sleepy_yawn': TutorialCoachNote(
    animatorsTip: 'Hold the wide yawn apex for several slow frames before easing the jaw shut and floating the sleepy Z symbols up.',
    recommendedTools: ['Onion Skin', 'Smooth Pen', 'Auto Between'],
    keyFrameNumbers: [1, 6, 11, 15],
  ),
  'heart_eyes_crush': TutorialCoachNote(
    animatorsTip: 'Pop the heart eyes slightly larger on frame 4 than frame 6 (overshoot & settle) so the reaction feels snappy.',
    recommendedTools: ['Heart Brush Tip', 'Onion Skin', 'Color Picker'],
    keyFrameNumbers: [1, 4, 7, 11],
  ),
  'head_nod_agree': TutorialCoachNote(
    animatorsTip: 'Lift the head slightly before each downward nod—shifting the eyes down along the curved face centerline sells 3D tilt.',
    recommendedTools: ['Onion Skin', 'Guide Lines', 'Pencil'],
    keyFrameNumbers: [1, 4, 7, 11],
  ),

  // 6. Stickman & Action
  'stickman_punch': TutorialCoachNote(
    animatorsTip: 'Hold the back-twist anticipation, flash a 1–2 frame speed smear across the full reach, then hold recoil for crisp impact.',
    recommendedTools: ['Onion Skin', 'Straight Line', 'Brush'],
    keyFrameNumbers: [1, 4, 7, 12],
  ),
  'stickman_backflip': TutorialCoachNote(
    animatorsTip: 'Make the mid-air tuck tight and compact so the rotation reads effortlessly, then open the legs out to spot the ground.',
    recommendedTools: ['Onion Skin', 'Circle Guide', 'Layers'],
    keyFrameNumbers: [1, 4, 8, 12, 16],
  ),
  'soccer_kick': TutorialCoachNote(
    animatorsTip: 'Freeze the exact boot-meets-ball contact frame with small impact rays—that brief pause sells tremendous kick power.',
    recommendedTools: ['Onion Skin', 'Guide Layer', 'Circle Tool'],
    keyFrameNumbers: [1, 6, 10, 14, 18],
  ),
  'anime_power_aura': TutorialCoachNote(
    animatorsTip: 'Draw sharp upward flame tongues that cycle on 2s while tiny debris pebbles rise slowly on a separate foreground layer.',
    recommendedTools: ['Layers', 'Glow/Blur Brush', 'Color Picker'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'katana_dash': TutorialCoachNote(
    animatorsTip: 'Use lingering cyan afterimage poses behind the dash and hold the quiet end stance so the speed contrast hits hard.',
    recommendedTools: ['Layers', 'Lasso Copy', 'Glow Brush'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'skateboard_ollie': TutorialCoachNote(
    animatorsTip: 'Pop the tail sharply onto the pavement first, then level the board horizontally mid-air directly under the bent knees.',
    recommendedTools: ['Onion Skin', 'Straight Line', 'Layers'],
    keyFrameNumbers: [1, 5, 10, 15],
  ),

  // 7. VFX & Elements
  'water_splash': TutorialCoachNote(
    animatorsTip: 'Shoot splash tendrils outward at steep angles first, breaking off into rounded droplets as gravity pulls them down.',
    recommendedTools: ['Onion Skin', 'Fill Bucket', 'Smooth Pen'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'explosion_puff': TutorialCoachNote(
    animatorsTip: 'Start with a blinding 2-frame spike star, expand bright billowing curls outward, then break clouds into drifting wisps.',
    recommendedTools: ['Onion Skin', 'Blur', 'Cloud Brush'],
    keyFrameNumbers: [1, 3, 7, 12],
  ),
  'lightning_strike': TutorialCoachNote(
    animatorsTip: 'Keep branches jagged and angular—flash pure white/yellow over dark core for just 2 frames so electricity snaps.',
    recommendedTools: ['Straight Line', 'Glow Brush', 'Dark Background'],
    keyFrameNumbers: [1, 4, 6, 9],
  ),
  'balloon_pop': TutorialCoachNote(
    animatorsTip: 'Build tension with gentle floating ease, then replace the whole balloon with outward rubber shreds on a single frame.',
    recommendedTools: ['Onion Skin', 'Circle Tool', 'Eraser'],
    keyFrameNumbers: [1, 7, 10, 14],
  ),
  'falling_leaf': TutorialCoachNote(
    animatorsTip: 'Tilt the leaf edge-on at the ends of each sweeping pendulum glide as air catches underneath it.',
    recommendedTools: ['Onion Skin', 'Smooth Pen', 'Fill Bucket'],
    keyFrameNumbers: [1, 6, 11, 16],
  ),
  'magic_sparkle': TutorialCoachNote(
    animatorsTip: 'Stagger twinkle peaks so big stars shrink right as smaller neighboring sparkles bloom open.',
    recommendedTools: ['Sparkle Tip', 'Color Picker', 'Layers'],
    keyFrameNumbers: [1, 4, 7, 10],
  ),
  'liquid_flourish': TutorialCoachNote(
    animatorsTip: 'Thin the ribbon tail where it stretches fastest and pinch off smaller trailing beads along the same curved arc.',
    recommendedTools: ['Smooth Pen', 'Onion Skin', 'Eraser'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),

  // 8. Creative & Motion
  'birthday_cake_loop': TutorialCoachNote(
    animatorsTip: 'Customize the cake colors and add handwritten text on the top layer to export a personal animated birthday GIF or video!',
    recommendedTools: ['Text Tool', 'Color Picker', 'Export GIF/MP4'],
    keyFrameNumbers: [1, 5, 8, 12],
  ),
  'subscribe_bell_cta': TutorialCoachNote(
    animatorsTip: 'Pop the bell slightly larger at ring impact and add 3 accent burst ticks—ideal as a transparent overlay for YouTube & Reels.',
    recommendedTools: ['Shapes', 'Text Tool', 'Transparent Export'],
    keyFrameNumbers: [1, 5, 8, 12],
  ),
  'kinetic_typography': TutorialCoachNote(
    animatorsTip: 'Stagger each letter by 2 frames so they ripple like a wave, adding slight vertical stretch during the upward pop.',
    recommendedTools: ['Text Tool', 'Select & Scale', 'Onion Skin'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'loading_morph_spinner': TutorialCoachNote(
    animatorsTip: 'Vary spacing along the ring so leading dots pull away while trailing dots catch up—classic smooth UI easing.',
    recommendedTools: ['Ruler Circle', 'Radial Symmetry', 'Circle Tool'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'cozy_rain_window': TutorialCoachNote(
    animatorsTip: 'Put rain streaks behind the window frame layer and loop gentle steam curls over the mug for relaxing lofi clips + audio.',
    recommendedTools: ['Layers', 'Audio Library', 'Straight Line'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'rocket_launch_story': TutorialCoachNote(
    animatorsTip: 'Jiggle the rocket 2px left/right during ignition buildup so the smooth upward acceleration feels massive.',
    recommendedTools: ['Layers', 'Select Nudge', 'Cloud Brush'],
    keyFrameNumbers: [1, 6, 11, 16, 20],
  ),
  'flower_bloom_timelapse': TutorialCoachNote(
    animatorsTip: 'Curve the stem slightly as it grows rather than shooting straight up, then unfold petals from tightly overlapped to open.',
    recommendedTools: ['Radial Mirror', 'Fill Bucket', 'Color Picker'],
    keyFrameNumbers: [1, 5, 10, 15, 18],
  ),
  'camera_zoom_storyboard': TutorialCoachNote(
    animatorsTip: 'Use the rule-of-thirds frame lines to keep the hero eye-line anchored smoothly as foreground mountains drift wider.',
    recommendedTools: ['Grid / Ruler', 'Layers', 'Select Scale'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),

  // 9. Master Practice
  'keys_and_inbetweens': TutorialCoachNote(
    animatorsTip: 'Block the crouch (#1), leap apex (#8), and landing settle (#16) first, then space inbetweens closer near the apex for authentic hang time.',
    recommendedTools: ['Onion Skin', 'Auto Between', 'Timeline'],
    keyFrameNumbers: [1, 5, 8, 12, 16],
  ),
  'arm_whip': TutorialCoachNote(
    animatorsTip: 'Delay each consecutive joint along the wave: root drives first, mid-links crest sequentially, and the tip snaps past on the final whip crack.',
    recommendedTools: ['Onion Skin', 'Smooth Pen', 'Straight Line'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'push_heavy_vs_light': TutorialCoachNote(
    animatorsTip: 'Steep 45-degree body lean, alternating micro-tremor holds, and slow initial crate creep sell crushing weight before momentum takes over.',
    recommendedTools: ['Onion Skin', 'Layers', 'Pencil'],
    keyFrameNumbers: [1, 6, 12, 18, 24],
  ),
  'pendulum_losing_energy': TutorialCoachNote(
    animatorsTip: 'Shrink swing amplitude smoothly on every return pass while maintaining consistent pendulum arc radius.',
    recommendedTools: ['Onion Skin', 'Arc Guide', 'Circle Tool'],
    keyFrameNumbers: [1, 6, 12, 18, 24],
  ),
  'sword_slash': TutorialCoachNote(
    animatorsTip: 'Pair an explosive body lunge with a progressive crescent smear spanning 120+ degrees across frames #5-#8, then hold a subtle settle.',
    recommendedTools: ['Onion Skin', 'Smooth Pen', 'Glow Brush'],
    keyFrameNumbers: [1, 4, 7, 11],
  ),
  'bird_flight': TutorialCoachNote(
    animatorsTip: 'Tuck wings softly on the upward recovery stroke and sweep wide downward—the body rises slightly as wings push down.',
    recommendedTools: ['Onion Skin', 'Smooth Pen', 'Layers'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'camera_parallax': TutorialCoachNote(
    animatorsTip: 'Keep every plane scrolling seamlessly by wrapping tiles at exact screen multiples: grass fastest, rolling hills medium, peaks slowest.',
    recommendedTools: ['Layers', 'Select Move', 'Grid'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'two_character_pass': TutorialCoachNote(
    animatorsTip: 'Rotate both heads along the ball arc to lock eye-line contact, and sink the receiver down 12px on catch to absorb momentum.',
    recommendedTools: ['Onion Skin', 'Arc Guide', 'Layers'],
    keyFrameNumbers: [1, 6, 10, 14, 19],
  ),
  'sword_combo_three_hit': TutorialCoachNote(
    animatorsTip: 'Vary attack angles—diagonal slash, rising uppercut, overhead slam—and hold a 1-frame impact pose before the shockwave erupts.',
    recommendedTools: ['Onion Skin', 'Smooth Pen', 'Straight Line'],
    keyFrameNumbers: [1, 5, 9, 14, 20, 24],
  ),
  'drape_cape_wind': TutorialCoachNote(
    animatorsTip: 'Pin the collar vertices completely stationary while propagating an increasing-amplitude S-wave toward the trailing hem.',
    recommendedTools: ['Onion Skin', 'Smooth Pen', 'Layers'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'dynamic_turnaround_360': TutorialCoachNote(
    animatorsTip: 'Maintain strict horizontal guides for head crown, shoulders, and hips so limb widths foreshorten smoothly without vertical popping.',
    recommendedTools: ['Grid', 'Onion Skin', 'Layers'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
  'heavy_monster_stomp': TutorialCoachNote(
    animatorsTip: 'Shift the entire ground and background sharply upward-then-down on frame #9 to sell seismic weight, while rocks launch along parabolic arcs.',
    recommendedTools: ['Onion Skin', 'Select Move', 'Straight Line'],
    keyFrameNumbers: [1, 6, 10, 14, 19],
  ),
  'perspective_chase_tunnel': TutorialCoachNote(
    animatorsTip: 'Space tunnel frames using exponential z-depth scaling (1 / z) so arches crawl slowly near the vanishing point and whip past the camera.',
    recommendedTools: ['Grid', 'Rectangle Tool', 'Onion Skin'],
    keyFrameNumbers: [1, 5, 9, 13],
  ),
};
