const std = @import("std");
const builtin = @import("builtin");
const imgui = @import("imgui");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");

pub const Details = struct {
    irony_version: Row(
        "Irony Version",
        \\Version of Irony that data was recorded with.
        \\Can be used to check what version of Irony was used to record old recordings.
        \\If blank, the data was recorded by version of Irony older than 2.4.0.
    ,
        model.IronyVersion,
        null,
        drawIronyVersion,
    ) = .{},
    game: Row(
        "Game",
        \\Game that the data was recorded from.
        \\You can open recordings of T8 inside T7 and recordings of T7 inside T8.
        \\If blank, the data was recorded by version of Irony older than 2.4.0.
    ,
        model.Game,
        null,
        drawGame,
    ) = .{},
    game_version: Row(
        "Game Version",
        \\Version of the game that the data was recorded from.
        \\Can be used to check what version the game was when an old recording was recorded.
        \\If blank, Irony failed to read the game version or data was recorded by version of Irony older than 2.4.0.
    ,
        model.GameVersion,
        .empty,
        drawGameVersion,
    ) = .{},
    source: Row(
        "Source",
        \\One of the following:
        \\Practice - Data was recorded inside practice mode.
        \\Live Game - Data was recorded while a live match was played.
        \\Replay Loading - Data was recorded during the fast game simulation while a replay was loading.
        \\Replay Playback - Data was recorded from a manual playback of an already loaded replay.
    ,
        model.Source,
        null,
        drawSource,
    ) = .{},
    match_phase: Row(
        "Match Phase",
        \\One of the following:
        \\Not In Match - Not inside a match. Most commonly in practice mode.
        \\Intro - Game is playing the character intro animations. The match is beginning.
        \\Outro - Game is playing the character outro or match draw animation. The match is ending.
        \\Round Start - Starting part of the round where the characters are unable to interact.
        \\Round End - Ending part of the round where the winner of the round is already decided.
        \\Mid Round - Main part of the round where the characters are fighting.
        \\In Between Rounds - Game is playing a stage transformation cinematic in between two rounds.
    ,
        model.MatchPhase,
        null,
        drawMatchPhase,
    ) = .{},
    frames_since_round_start: Row(
        "Since Round Start",
        \\Number of frames that passed since round start.
        \\Does not increase beyond 65535.
    ,
        u32,
        null,
        drawU32,
    ) = .{},
    frames_left_in_round: Row(
        "Frames Left In Round",
        \\Number of frames left before the round clock hits zero.
        \\Can freeze during rage arts.
    ,
        u32,
        null,
        drawU32,
    ) = .{},
    stage: Row(
        "Stage",
        "Stage that players are currently playing on.",
        EntityIdName,
        null,
        drawEntityIdName,
    ) = .{},
    player_name: Row(
        "Player Name",
        \\Name of the player.
    ,
        model.PlayerName,
        .empty,
        drawPlayerName,
    ) = .{},
    rounds_won: Row(
        "Rounds Won",
        \\Number of rounds that the player won in the current match.
    ,
        u32,
        null,
        drawU32,
    ) = .{},
    rounds_needed_to_win: Row(
        "Rounds Needed To Win",
        \\Number of rounds that the player needs to win to win the current match.
    ,
        u32,
        null,
        drawU32,
    ) = .{},
    health: Row(
        "Health",
        "Health points that keep the player in the fight.",
        u32,
        null,
        drawU32,
    ) = .{},
    recoverable_health: Row(
        "Recoverable Health",
        "Health points that the player can recover.",
        u32,
        null,
        drawU32,
    ) = .{},
    health_recover_limit: Row(
        "Health Recover Limit",
        "Limit to health points that the player can reach by recovering all recoverable health.",
        u32,
        null,
        drawU32,
    ) = .{},
    max_health: Row(
        "Max Health",
        "Health points that the player has when the health bar is full.",
        u32,
        null,
        drawU32,
    ) = .{},
    rage: Row(
        "Rage",
        \\One of the following:
        \\Available - Rage not active but can get activated once player's health drops low enough.
        \\Activated - Player's health dropped low enough to activate rage, but player did not use rage art yet.
        \\Used Up - Player previously used rage art and therefore can no longer enter rage in this round.
    ,
        model.Rage,
        null,
        drawRage,
    ) = .{},
    heat: Row(
        "Heat",
        \\One of the following:
        \\Available - Heat not yet activated but can get activated with a heat burst or heat engager.
        \\Activated - Player is currently in heat. The amount of heat bar remaining is displayed as a percentage.
        \\Used Up - Heat already used up and player can no longer enter heat in this round.
    ,
        model.Heat,
        null,
        drawHeat,
    ) = .{},
    character: Row(
        "Character",
        "Character that the player is currently playing.",
        EntityIdName,
        null,
        drawEntityIdName,
    ) = .{},
    animation_id: Row(
        "Animation ID",
        "ID of the animation that the character is currently performing.",
        u32,
        null,
        drawU32,
    ) = .{},
    animation_frame: Row(
        "Animation Frame",
        \\Index of the currently playing frame inside the current animation.
        \\Usually, gets set to 1 at the start of a new animation and increases by 1 each frame.
        \\However, there are situations where the game can freeze animations.
        \\This results in this number not increasing during that freeze.
    ,
        u32,
        null,
        drawU32,
    ) = .{},
    animation_total_frames: Row(
        "Animation Total Frames",
        \\For most animations, this number indicates the last frame of the animation.
        \\For some animations, the "Animation Frame" can go above this number.
        \\This happens when the player is in recovery state, but has delayed recovery because of not holding back.
        \\As soon as player does any input from this state, the game will transition to the next animation.
    ,
        u32,
        null,
        drawU32,
    ) = .{},
    animation_length: Row(
        "Animation Length",
        \\Full length of the animation in frames.
        \\For most animations, same as "Animation Total Frames".
        \\For animations with delayed recovery, this number also includes the delayed recovery frames.
        \\The game uses it in some realignment calculations.
    ,
        u32,
        null,
        drawU32,
    ) = .{},
    move_phase: Row(
        "Move Phase",
        \\One of the following:
        \\Neutral - Moving freely.
        \\Start Up - Attack is winding up. Getting hit results in getting counter-hit.
        \\Active - Game is currently checking hit line hurt cylinder intersections.
        \\Active Recovery - Active frame that got turned into recovery because of the attack already connecting.
        \\Recovery - Move is cooling down. Player is unable to interact until recovery ends.
    ,
        model.MovePhase,
        null,
        drawMovePhase,
    ) = .{},
    move_frame: Row(
        "Move Frame",
        \\In most situations, same as "Animation Frame".
        \\However, in situations where the game freezes either player's animation, this number stops increasing in value.
        \\This causes the value to diverge from "Animation Frame", but makes the value better for frame data math.
    ,
        u32,
        null,
        drawU32,
    ) = .{},
    startup_frames: Row(
        "Startup Frames",
        \\Number of frames that the current attack is in start up phase.
        \\Frames in which either player's animation is frozen are not counted in this value.
        \\The value outside brackets indicates the startup frames in the current interaction.
        \\The values inside brackets indicate the minimum and maximum possible startup frames for the current attack.
    ,
        model.U32ActualMinMax,
        .nulls,
        drawU32ActualMinMax,
    ) = .{},
    active_frames: Row(
        "Active Frames",
        \\Number of frames that the current attack is in active phase.
        \\The value outside brackets indicates the active frames in the current interaction.
        \\The value inside brackets indicates the maximum possible active frames for the current attack.
    ,
        model.U32ActualMax,
        .nulls,
        drawU32ActualMax,
    ) = .{},
    recovery_frames: Row(
        "Recovery Frames",
        \\Number of frames that the current move is in recovery phase.
        \\Frames in which either player's animation is frozen are not counted in this value.
        \\The value outside brackets indicates the recovery frames in the current interaction.
        \\The values inside brackets indicate the minimum and maximum possible recovery frames for the current move.
    ,
        model.U32ActualMinMax,
        .nulls,
        drawU32ActualMinMax,
    ) = .{},
    total_frames: Row(
        "Total Frames",
        \\For most moves, same as "Animation Total Frames".
        \\However, frames in which either player's animation is frozen are not counted in this value.
        \\This causes the value to diverge from "Animation Total Frames", but makes the value better for frame data math.
    ,
        u32,
        null,
        drawU32,
    ) = .{},
    frame_advantage: Row(
        "Frame Advantage",
        \\Difference of recovery time in frames between the player and his opponent.
        \\Positive value indicates the player recovering sooner than the opponent.
        \\Negative value indicates the opponent recovering sooner than the player.
        \\Zero indicates simultaneous recovery.
        \\The value outside brackets indicates the frame advantage in the current interaction.
        \\The values inside brackets indicate the minimum and maximum possible frame advantage for the current move.
    ,
        model.I32ActualMinMax,
        .nulls,
        drawI32ActualMinMax,
    ) = .{},
    attack_type: Row(
        "Attack Type",
        \\One of the following:
        \\High - Blocked by standing guard. Crushed by crouching.
        \\Mid - Blocked by standing guard. Hits crouching guard.
        \\Low - Hits standing guard. Blocked by crouching guard. Low-crushable.
        \\Special Low - Blocked by standing guard. Blocked by crouching guard. Low-crushable.
        \\Unblockable High - Hits standing guard. Crushed by crouching.
        \\Unblockable Mid - Hits standing guard. Hits crouching guard.
        \\Unblockable Low - Hits standing guard. Hits crouching guard. Low-crushable.
        \\Throw - Appears during throw animations, after the active frames of the throw.
        \\Projectile - Not sure how this works.
        \\Anti-Air Only - Only hits airborne targets. Everything else crushes it.
    ,
        model.AttackType,
        .not_attack,
        drawAttackType,
    ) = .{},
    attack_range: Row(
        "Attack Range [m]",
        \\Distance between the most exposed point on player's hurt cylinders taken 1 frame before the start of the
        \\attack animation and the furthest reaching point on attack's hit lines.
        \\Everything is first projected to the line that points in the direction the player is facing at the first
        \\frame of attack animation. The distance is then measured on that projection line.
    ,
        f32,
        null,
        drawF32Div100,
    ) = .{},
    attack_height: Row(
        "Attack Height [cm]",
        "Distances from the floor to the lowest and highest points of attack hit lines in the current move.",
        model.F32MinMax,
        .nulls,
        drawF32MinMax,
    ) = .{},
    recovery_range: Row(
        "Recovery Range [m]",
        \\Distance between the furthest reaching point on attack's hit lines and the most exposed point on player's
        \\hurt cylinders taken at the last recovery frame.
        \\Everything is first projected to the line that points in the direction the player was facing at the first
        \\frame of attack animation. The distance is then measured on that projection line.
        \\Positive value indicates that the player recovered behind attack's hit lines.
        \\Negative value indicates that the player recovered in front of attack's hit lines.
    ,
        f32,
        null,
        drawF32Div100,
    ) = .{},
    hit_outcome: Row(
        "Hit Outcome",
        "Outcome of the hit line hurt cylinder interaction.",
        model.HitOutcome,
        .none,
        drawHitOutcome,
    ) = .{},
    combo_hits: Row(
        "Combo Hits",
        \\Number of hits landed during the current combo.
    ,
        u32,
        0,
        drawU32,
    ) = .{},
    combo_damage: Row(
        "Combo Damage",
        \\Damage inflicted on the opponent during the current combo.
    ,
        u32,
        0,
        drawU32,
    ) = .{},
    posture: Row(
        "Posture",
        \\One of the following:
        \\Standing - Can block mid and high attacks. Gets hit by low attacks.
        \\Crouching - Can block low attacks. Gets hit by mid attacks. Crushes high attacks.
        \\Downed Face Up - Gets hit by mid and low attacks. Crushes high attacks.
        \\Downed Face Down - Gets hit by mid and low attacks. Crushes high attacks.
        \\Airborne - Getting hit results in getting floated. May or may not crush low or high attacks.
    ,
        model.Posture,
        null,
        drawPosture,
    ) = .{},
    blocking: Row(
        "Blocking",
        \\One of the following:
        \\Not - Not blocking a single type of attack.
        \\Neutral Mids - Blocks some high, mid, and special low attacks.
        \\Fully Mids - Blocks all high, mid, and special low attacks.
        \\Neutral Lows - Blocks some low and special low attacks.
        \\Fully Lows - Blocks all low and special low attacks.
    ,
        model.Blocking,
        null,
        drawBlocking,
    ) = .{},
    crushing: Row(
        "Crushing",
        \\Zero, one or more of the following:
        \\Everything - Every attack is guaranteed to whiff. Player is invincible.
        \\Highs - High attacks are guaranteed to whiff.
        \\UB Highs - Unblockable high attacks are guaranteed to whiff.
        \\Lows - Low, unblockable low and special low attacks are guaranteed to whiff.
        \\Anti-Airs - Anti-air attacks are guaranteed to whiff.
        \\Power-Crushing - Absorbs non low and non throw attacks.
    ,
        model.Crushing,
        null,
        drawCrushing,
    ) = .{},
    realignment_mode: Row(
        "Realignment Mode",
        \\How the body turns towards the opponent. Family first, then the details.
        \\None - Does not turn.
        \\Face Movement - Body instantly faces the player's own movement direction.
        \\Post Active - Slowly turns during recovery.
        \\Finished - Turning has ended for the rest of the move.
        \\Standard - Spreads the turn until the first active frame. Max 3 degrees per frame early, 14 later.
        \\Slow - Like standard but with lower limits. Pauses while the opponent is starting a side movement.
        \\Gradual - Turns a growing part of the angle each frame. The number is the max degrees per frame.
        \\Homing - Spreads the turn until the first active frame. Max 30 degrees per frame.
        \\Arc - Movement curves away from the opponent. The number is the max angle in degrees.
        \\Proportional - Turns the given part of the angle each frame.
        \\One-Sided - Only follows an opponent that stays on one side. Like slow until 8 frames before the first active frame,
        \\then turns up to 10 degrees per frame towards the front or back, without a budget, until the move ends.
        \\Stops for the rest of the move once the opponent moves to the other side (see "Realignment End").
        \\Capped - Spreads the turn until the first active frame. The number is the max degrees per frame, halved later.
        \\Face World Origin - Turns towards the world origin, which is not necessarily the stage center.
        \\Half - Halves the limits.
        \\Plus - Raises the later limit.
        \\Back - Turns the back towards the opponent.
        \\Front Or Back - Turns the closer of front or back towards the opponent.
        \\With Movement - Also turns the direction of movement.
        \\Far - Only turns when far from the opponent.
        \\Offset - Aims 10 degrees off the opponent.
        \\With Budget - Stops for the rest of the move after turning 180 degrees. Used while running.
        \\By Distance - The turned part depends on the distance to the opponent.
        \\Tracks Side Movement - Turns towards an opponent that starts moving sideways.
    ,
        model.Realignment,
        .none,
        drawRealignmentMode,
    ) = .{},
    realignment_turns: Row(
        "Realignment Turns",
        \\What the current realignment mode turns. One of the following:
        \\Nothing - Does not turn anything.
        \\Body - Turns only the direction the body is facing. Movement direction stays the same.
        \\Body And Movement - Turns both the direction the body is facing and the movement direction.
    ,
        model.RealignmentTurns,
        .nothing,
        drawRealignmentTurns,
    ) = .{},
    realignment_target: Row(
        "Realignment Target",
        \\What the current realignment mode turns towards. One of the following:
        \\None - Does not turn towards anything.
        \\Opponent - Turns towards the opponent.
        \\Movement - Turns towards the player's own movement direction.
        \\World Origin - Turns towards the world origin, which is not necessarily the stage center.
        \\When the realignment aims at an angle next to the target, the angle is shown in brackets as offset.
    ,
        RealignmentTargetWithOffset,
        .{ .target = .none, .offset = 0 },
        drawRealignmentTarget,
    ) = .{},
    realignment_facing: Row(
        "Realignment Facing",
        \\Which side of the body the current realignment mode turns towards the target. One of the following:
        \\None - Does not turn towards anything.
        \\Front - Turns the front of the body towards the target.
        \\Back - Turns the back of the body towards the target.
        \\Front Or Back - Turns whichever of front or back is closer towards the target.
    ,
        model.RealignmentFacing,
        .none,
        drawRealignmentFacing,
    ) = .{},
    realignment_speed: Row(
        "Realignment Speed",
        \\How fast the current realignment mode turns towards the target. Angles are per frame.
        \\None - Does not turn.
        \\Instant - Turns all the way to the target every frame.
        \\Spread To Active - Spreads the remaining angle evenly over the frames left until the first active frame.
        \\The turn per frame is limited by the early max for the first frames, then by the later max.
        \\While airborne, the turn per frame is limited by the airborne max.
        \\Fraction - Turns the given fraction of the remaining angle every frame.
        \\By Distance - The fraction gets bigger the further away the opponent is.
        \\Gradual - Turns a growing part of the remaining angle, reaching the full angle after the given frames.
        \\The turn per frame is limited by the max.
        \\Over Move - Reaches the full angle at the end of the move.
        \\Over Airborne End Or Move - Reaches the full angle when the move's airborne phase ends, or at the end of the
        \\move if it has no airborne phase. Stops turning after that.
        \\Spread Over Recovery - Starting 5 frames after the first active frame and every 5 frames after that, spreads the
        \\remaining angle over the remaining frames of the move, max 3° per frame. Skipped while the opponent is 120° or
        \\more away. Can stop early, for example when the player lands after the active frames of a move with an airborne
        \\phase.
    ,
        model.RealignmentSpeed,
        .none,
        drawRealignmentSpeed,
    ) = .{},
    realignment_reaction: Row(
        "Realignment Reaction",
        \\How the current realignment mode reacts to the opponent starting a sideways movement.
        \\The opponent is starting a sideways movement while their "Starting Side Movement" is "Yes".
        \\One of the following:
        \\None - Does not react.
        \\Fixed Turn - Turns the side of the body shown in "Realignment Facing" towards the opponent's position at the
        \\moment the reaction happened, spread over the frames left until the first active frame, max 14° per frame.
        \\The realignment mode becomes "Finished", so the turn does not follow the opponent any more.
        \\The turn itself is shown in "Fixed Turn".
        \\Early Fixed Turn - Same as fixed turn but can only be triggered during the first 8 frames of the move.
        \\Pause - Stops turning while the opponent is starting sideways movement, then resumes turning normally.
        \\Reactions only happen during attacks.
    ,
        model.RealignmentSideMovementReaction,
        .none,
        drawRealignmentSideMovementReaction,
    ) = .{},
    starting_side_movement: Row(
        "Starting Side Movement",
        \\Whether the player is in the first frames of a sideways movement and, if "Yes", how many of those frames are left.
        \\It normally occurs during sidesteps, side walks, side rolls and attacks with built-in sideways movement.
        \\Opponent's attacks react to it as described in their "Realignment Reaction".
        \\When the value is "No", the remaining cooldown, if any, before it can be set to "Yes" again is displayed.
    ,
        StartingSideMovement,
        null,
        drawStartingSideMovement,
    ) = .{},
    realignment_budget: Row(
        "Realignment Budget [°]",
        \\Used realignment angle / maximum realignment angle during the current move.
        \\The maximum is set by the realignment mode.
        \\Used angle is negative when turning in the opposite direction. Turning back refunds the used angle.
        \\When the used angle reaches the maximum, the realignment mode switches to "Post Active" or "Finished".
    ,
        model.RealignmentBudget,
        null,
        drawRealignmentBudget,
    ) = .{},
    realignment_end: Row(
        "Realignment End",
        \\When the current realignment mode stops on its own. One of the following:
        \\Move End - Keeps going until the move ends.
        \\At Active - Stops on the first active frame. Slow realignment only stops on a frame where it turns, so pausing
        \\on the first active frame delays the stop.
        \\3 Frames After Active - Stops 3 frames after the first active frame.
        \\Opponent Moves Left - Keeps going until the move ends, but stops for the rest of the move once the direction
        \\to the opponent turns at least 5 degrees to the left, or at least 120 degrees to the right. The direction is
        \\compared to the one when the check started, normally 8 frames before the first active frame, or earlier if
        \\the realignment paused before that. The movement of both players counts.
        \\Opponent Moves Right - Same as above, mirrored: at least 5 degrees to the right, or at least 120 degrees to the left.
        \\Running out of realignment budget also ends the mode, see "Realignment Budget".
    ,
        model.RealignmentEnd,
        .move_end,
        drawRealignmentEnd,
    ) = .{},
    fixed_turn: Row(
        "Fixed Turn [°/f]",
        \\Turn by a fixed angle every frame, for a fixed number of frames. Works independently of the realignment mode.
        \\Started by realignment reactions, "Post Active" realignment and some moves at the start of the move.
        \\It keeps turning even when the realignment mode is "None" or "Finished".
        \\Some realignment modes override it, others turn on top of it.
        \\Positive value indicates turning left.
        \\Negative value indicates turning right.
    ,
        model.FixedTurn,
        .none,
        drawFixedTurn,
    ) = .{},
    fixed_turn_effect: Row(
        "Fixed Turn Effect",
        \\How the current realignment mode affects the fixed turn. One of the following:
        \\None - There is no fixed turn.
        \\Sole - The body turns exactly by the fixed turn. The realignment mode does not turn the body.
        \\Combined - The realignment mode also turns the body. Both turns add up.
        \\With "Arc" realignment, the body also moves 1/5 of the way towards the arc direction every frame, which partly
        \\undoes the fixed turn.
        \\Overridden - The realignment mode sets the body direction every frame. The fixed turn has no effect.
    ,
        model.FixedTurnEffect,
        .none,
        drawFixedTurnEffect,
    ) = .{},
    can_interact: Row(
        "Can Interact",
        "Whether the player is able to influence the game simulation using inputs.",
        bool,
        null,
        drawYesNo,
    ) = .{},
    can_move: Row(
        "Can Move",
        "Whether the player is free to move using normal directional input.",
        bool,
        null,
        drawYesNo,
    ) = .{},
    throw_escape_phase: Row(
        "Throw Escape Phase",
        \\One of the following:
        \\In Escape Window - Player is able to input buttons to escape the throw.
        \\Escape Success - Player succeeded in escaping the throw.
        \\Escape Fail - Player failed in escaping the throw.
    ,
        model.ThrowEscapePhase,
        null,
        drawThrowEscapePhase,
    ) = .{},
    throw_escape_input_mode: Row(
        "Throw Escape Input Mode",
        \\One of the following:
        \\Press - Player has to press the correct throw escape input inside the throw escape window.
        \\Hold - Player can start holding the correct throw escape input before the throw escape window starts.
    ,
        model.ThrowEscapeInputMode,
        null,
        drawThrowEscapeInputMode,
    ) = .{},
    correct_throw_escape: Row(
        "Correct Throw Escape",
        \\One of the following:
        \\1 - The current throw can be escaped by inputting only left punch.
        \\2 - The current throw can be escaped by inputting only right punch.
        \\1+2 - The current throw can be escaped by inputting left and right punch simultaneously.
        \\1 or 2 - The current throw can be escaped by inputting either only left punch or only right punch.
    ,
        model.ThrowEscapeInputs,
        .{},
        drawThrowEscapeInputs,
    ) = .{},
    attempted_throw_escape: Row(
        "Attempted Throw Escape",
        \\One of the following:
        \\1 - Player attempted to escape the throw by inputting only left punch.
        \\2 - Player attempted to escape the throw by inputting only right punch.
        \\1+2 - Player attempted to escape the throw by inputting left and right punch simultaneously.
    ,
        model.ThrowEscapeInput,
        .none,
        drawThrowEscapeInput,
    ) = .{},
    throw_escape_attempt_timing: Row(
        "Throw Escape Attempt Timing",
        \\One of the following:
        \\On Time - Player inputted the escape attempt inside the escape window.
        \\Late - Player inputted the escape attempt after the escape window ended.
    ,
        model.ThrowEscapeTiming,
        null,
        drawThrowEscapeTiming,
    ) = .{},
    input: Row(
        "Input",
        \\Input that the player is holding down with his input device at the current frame.
        \\Combination of following symbols:
        \\u - Up input.
        \\d - Down input.
        \\f - Forward input.
        \\b - Back input.
        \\1 - Left punch input.
        \\2 - Right punch input.
        \\3 - Left kick input.
        \\4 - Right kick input.
        \\SS - Special style input.
        \\H - Heat input.
        \\R - Rage input.
    ,
        model.Input,
        null,
        drawInput,
    ) = .{},
    effective_input: Row(
        "Effective Input",
        \\Input that the game logic sees as being held down at the current frame by the player.
        \\Usually same as "Input", but differs when player is using special style in T8.
        \\Then it displays the result of special style input being translated into standard input.
    ,
        model.Input,
        null,
        drawInput,
    ) = .{},
    in_special_style: Row(
        "In Special Style",
        "Whether the player is using special style mode that enables simplified, beginner friendly attack input.",
        bool,
        null,
        drawYesNo,
    ) = .{},
    distance_to_opponent: Row(
        "Distance To Opponent [m]",
        \\Distance between the most exposed points on player's and opponent's hurt cylinders.
        \\Both points are first projected to the line that connects player's and opponent's centroid floor projection.
        \\The distance is then measured on that projection line.
    ,
        f32,
        null,
        drawF32Div100,
    ) = .{},
    centroid_distance: Row(
        "Centroid Distance [m]",
        \\Distance between player's and opponent's centroid floor projections.
        \\The game uses this distance in some realignment calculations.
    ,
        f32,
        null,
        drawF32Div100,
    ) = .{},
    speed_to_opponent: Row(
        "Speed To Opponent [cm/f]",
        \\How much the distance to opponent decreased since the previous frame.
        \\Positive value indicates the players getting closer to each other.
        \\Negative value indicates the players getting further away from each other.
    ,
        f32,
        null,
        drawF32,
    ) = .{},
    sideways_speed: Row(
        "Sideways Speed [cm/f]",
        \\How fast the player moved sideways relative to the opponent since the previous frame.
        \\It is the part of the player's own movement that is perpendicular to the line connecting player's and
        \\opponent's centroid floor projections.
        \\Positive value indicates moving left. Negative value indicates moving right.
    ,
        f32,
        null,
        drawF32,
    ) = .{},
    angle_to_body: Row(
        "Angle To Body [°]",
        \\Player's angle relative to the direction the opponent's body is facing.
        \\Angle between the line that connects player's and opponent's centroid floor projections and the direction
        \\opponent's body is facing.
        \\Negative value indicates player being on the left side of the opponent.
        \\Positive value indicates player being on the right side of the opponent.
    ,
        f32,
        null,
        drawF32Degrees,
    ) = .{},
    body_rotation_speed: Row(
        "Body Rotation Speed [°/f]",
        \\How much the direction the player body's froward direction changed since the previous frame.
        \\Positive value indicates turning left.
        \\Negative value indicates turning right.
    ,
        f32,
        null,
        drawF32Degrees,
    ) = .{},
    angle_to_movement: Row(
        "Angle To Movement [°]",
        \\Player's angle relative to the opponent's movement direction.
        \\Angle between the line that connects player's and opponent's centroid floor projections and opponent's
        \\movement direction.
        \\Negative value indicates player being on the left side of the opponent's movement direction.
        \\Positive value indicates player being on the right side of the opponent's movement direction.
    ,
        f32,
        null,
        drawF32Degrees,
    ) = .{},
    movement_rotation_speed: Row(
        "Movement Rotation Speed [°/f]",
        \\How much the player's movement direction changed since the previous frame.
        \\Positive value indicates turning left.
        \\Negative value indicates turning right.
    ,
        f32,
        null,
        drawF32Degrees,
    ) = .{},
    distance_to_wall: Row(
        "Distance To Wall [m]",
        \\How far the player would need to move away from the opponent until any of the player's wall colliders touches
        \\a wall. Zero means that a wall collider is already touching a wall.
        \\Broken walls are ignored.
    ,
        f32,
        null,
        drawF32Div100,
    ) = .{},
    centroid_distance_to_wall: Row(
        "Centroid Distance To Wall [m]",
        \\Distance between the player's centroid and the intersection point of the line that connects player's and
        \\opponent's centroid with the closest wall behind the player.
        \\Broken walls are ignored.
    ,
        f32,
        null,
        drawF32Div100,
    ) = .{},
    angle_to_wall: Row(
        "Angle To Wall [°]",
        \\Angle between the line that connects player's and opponent's centroid and the closest wall behind the player
        \\that intersects with that line.
        \\Negative value indicates wall being on the right side of the player.
        \\Positive value indicates wall being on the left side of the player.
        \\Broken walls are ignored.
    ,
        f32,
        null,
        drawF32Degrees,
    ) = .{},
    hit_lines_height: Row(
        "Hit Lines Height [cm]",
        "Distances from the floor to the lowest and highest points of player's hit lines in the current frame.",
        model.F32MinMax,
        .nulls,
        drawF32MinMax,
    ) = .{},
    projectiles_height: Row(
        "Projectiles Height [cm]",
        "Distances from the floor to the lowest and highest points of player's projectiles in the current frame.",
        model.F32MinMax,
        .nulls,
        drawF32MinMax,
    ) = .{},
    hurt_cylinders_height: Row(
        "Hurt Cylinders Height [cm]",
        "Distances from the floor to the lowest and highest points of player's hurt cylinders in the current frame.",
        model.F32MinMax,
        .nulls,
        drawF32MinMax,
    ) = .{},

    const Self = @This();

    pub fn processFrame(
        self: *Self,
        settings: *const model.DetailsSettings,
        frame: *const model.Frame,
        previous_frame: ?*const model.Frame,
        catalog: ?*const game.Catalog,
    ) void {
        const id_1 = getColumnPlayerId(frame, settings.column_1);
        const id_2 = getColumnPlayerId(frame, settings.column_2);
        const c1 = frame.getPlayerById(id_1);
        const c2 = frame.getPlayerById(id_2);
        const p1 = if (previous_frame) |f| f.getPlayerById(id_1) else null;
        const p2 = if (previous_frame) |f| f.getPlayerById(id_2) else null;
        const s = settings;
        self.irony_version.processFrame(s, frame.irony_version, frame.irony_version);
        self.game.processFrame(s, frame.game, frame.game);
        self.game_version.processFrame(s, frame.game_version, frame.game_version);
        self.source.processFrame(s, frame.source, frame.source);
        self.match_phase.processFrame(s, frame.match_phase, frame.match_phase);
        self.frames_since_round_start.processFrame(s, frame.frames_since_round_start, frame.frames_since_round_start);
        self.frames_left_in_round.processFrame(s, frame.frames_left_in_round, frame.frames_left_in_round);
        const stage = findEntityIdName(frame, frame.stage_id, catalog, game.Catalog.findStage);
        self.stage.processFrame(s, stage, stage);
        self.player_name.processFrame(s, c1.name, c2.name);
        self.rounds_won.processFrame(s, c1.rounds_won, c2.rounds_won);
        self.rounds_needed_to_win.processFrame(s, frame.rounds_needed_to_win, frame.rounds_needed_to_win);
        self.health.processFrame(s, c1.health, c2.health);
        self.recoverable_health.processFrame(s, c1.getRecoverableHealth(), c2.getRecoverableHealth());
        self.health_recover_limit.processFrame(s, c1.health_recover_limit, c2.health_recover_limit);
        self.max_health.processFrame(s, c1.max_health, c2.max_health);
        self.rage.processFrame(s, c1.rage, c2.rage);
        self.heat.processFrame(s, c1.heat, c2.heat);
        self.character.processFrame(
            s,
            findEntityIdName(frame, c1.character_id, catalog, game.Catalog.findCharacter),
            findEntityIdName(frame, c2.character_id, catalog, game.Catalog.findCharacter),
        );
        self.animation_id.processFrame(s, c1.animation_id, c2.animation_id);
        self.animation_frame.processFrame(s, c1.animation_frame, c2.animation_frame);
        self.animation_total_frames.processFrame(s, c1.animation_total_frames, c2.animation_total_frames);
        self.animation_length.processFrame(s, c1.animation_length, c2.animation_length);
        self.move_phase.processFrame(s, c1.move_phase, c2.move_phase);
        self.move_frame.processFrame(s, c1.getMoveFrame(), c2.getMoveFrame());
        self.startup_frames.processFrame(s, c1.getStartupFrames(), c2.getStartupFrames());
        self.active_frames.processFrame(s, c1.getActiveFrames(), c2.getActiveFrames());
        self.recovery_frames.processFrame(s, c1.getRecoveryFrames(), c2.getRecoveryFrames());
        self.total_frames.processFrame(s, c1.getTotalFrames(), c2.getTotalFrames());
        self.frame_advantage.processFrame(s, c1.getFrameAdvantage(c2), c2.getFrameAdvantage(c1));
        self.attack_type.processFrame(s, c1.attack_type, c2.attack_type);
        self.attack_range.processFrame(s, c1.attack_range, c2.attack_range);
        self.attack_height.processFrame(s, c1.getAttackHeight(frame.floor_z), c2.getAttackHeight(frame.floor_z));
        self.recovery_range.processFrame(s, c1.recovery_range, c2.recovery_range);
        self.hit_outcome.processFrame(s, c1.hit_outcome, c2.hit_outcome);
        self.combo_hits.processFrame(s, c1.combo_hits, c2.combo_hits);
        self.combo_damage.processFrame(s, c1.combo_damage, c2.combo_damage);
        self.posture.processFrame(s, c1.posture, c2.posture);
        self.blocking.processFrame(s, c1.blocking, c2.blocking);
        self.crushing.processFrame(s, c1.crushing, c2.crushing);
        self.realignment_mode.processFrame(s, c1.realignment, c2.realignment);
        self.realignment_turns.processFrame(
            s,
            if (c1.realignment) |r| r.getTurns() else null,
            if (c2.realignment) |r| r.getTurns() else null,
        );
        self.realignment_target.processFrame(
            s,
            if (c1.realignment) |r| .fromRealignment(r) else null,
            if (c2.realignment) |r| .fromRealignment(r) else null,
        );
        self.realignment_facing.processFrame(
            s,
            if (c1.realignment) |r| r.getFacing(c1.animation_frame, c1.animation_active_start) else null,
            if (c2.realignment) |r| r.getFacing(c2.animation_frame, c2.animation_active_start) else null,
        );
        self.realignment_speed.processFrame(
            s,
            if (c1.realignment) |r| r.getSpeed(c1.animation_frame, c1.animation_active_start) else null,
            if (c2.realignment) |r| r.getSpeed(c2.animation_frame, c2.animation_active_start) else null,
        );
        self.realignment_reaction.processFrame(
            s,
            if (c1.realignment) |r| r.getSideMovementReaction(c1.animation_frame, c1.animation_active_start) else null,
            if (c2.realignment) |r| r.getSideMovementReaction(c2.animation_frame, c2.animation_active_start) else null,
        );
        self.starting_side_movement.processFrame(s, .fromPlayer(c1), .fromPlayer(c2));
        self.realignment_budget.processFrame(s, c1.realignment_budget, c2.realignment_budget);
        self.realignment_end.processFrame(
            s,
            if (c1.realignment) |r| r.getEnd() else null,
            if (c2.realignment) |r| r.getEnd() else null,
        );
        self.fixed_turn.processFrame(s, c1.fixed_turn, c2.fixed_turn);
        self.fixed_turn_effect.processFrame(s, c1.getFixedTurnEffect(c2), c2.getFixedTurnEffect(c1));
        self.can_interact.processFrame(s, c1.can_interact, c2.can_interact);
        self.can_move.processFrame(s, c1.can_move, c2.can_move);
        self.throw_escape_phase.processFrame(
            s,
            if (c1.throw_escape) |*t| t.phase else null,
            if (c2.throw_escape) |*t| t.phase else null,
        );
        self.throw_escape_input_mode.processFrame(
            s,
            if (c1.throw_escape) |*t| t.input_mode else null,
            if (c2.throw_escape) |*t| t.input_mode else null,
        );
        self.correct_throw_escape.processFrame(
            s,
            if (c1.throw_escape) |*t| t.correct_inputs else null,
            if (c2.throw_escape) |*t| t.correct_inputs else null,
        );
        self.attempted_throw_escape.processFrame(
            s,
            if (c1.throw_escape) |*t| t.attempted_input else null,
            if (c2.throw_escape) |*t| t.attempted_input else null,
        );
        self.throw_escape_attempt_timing.processFrame(
            s,
            if (c1.throw_escape) |*t| switch (t.attempted_input) {
                .none => null,
                else => t.attempt_timing,
            } else null,
            if (c2.throw_escape) |*t| switch (t.attempted_input) {
                .none => null,
                else => t.attempt_timing,
            } else null,
        );
        self.input.processFrame(s, c1.input, c2.input);
        self.effective_input.processFrame(s, c1.effective_input, c2.effective_input);
        self.in_special_style.processFrame(s, c1.in_special_style, c2.in_special_style);
        self.distance_to_opponent.processFrame(s, c1.getDistanceTo(c2), c2.getDistanceTo(c1));
        self.centroid_distance.processFrame(
            s,
            c1.getCentroidDistanceTo(c2),
            c2.getCentroidDistanceTo(c1),
        );
        self.speed_to_opponent.processFrame(
            s,
            if (p1) |p| c1.getSpeedTo(c2, p, p2.?) else null,
            if (p2) |p| c2.getSpeedTo(c1, p, p1.?) else null,
        );
        self.sideways_speed.processFrame(
            s,
            if (p1) |p| c1.getSidewaysSpeedTo(c2, p) else null,
            if (p2) |p| c2.getSidewaysSpeedTo(c1, p) else null,
        );
        self.angle_to_body.processFrame(s, c1.getAngleToBody(c2), c2.getAngleToBody(c1));
        self.body_rotation_speed.processFrame(
            s,
            if (p1) |p| c1.getBodyRotationSpeed(p) else null,
            if (p2) |p| c2.getBodyRotationSpeed(p) else null,
        );
        self.angle_to_movement.processFrame(s, c1.getAngleToMovement(c2), c2.getAngleToMovement(c1));
        self.movement_rotation_speed.processFrame(
            s,
            if (p1) |p| c1.getMovementRotationSpeed(p) else null,
            if (p2) |p| c2.getMovementRotationSpeed(p) else null,
        );
        self.distance_to_wall.processFrame(
            s,
            c1.getDistanceToWall(c2, frame.walls.asSlice()),
            c2.getDistanceToWall(c1, frame.walls.asSlice()),
        );
        self.centroid_distance_to_wall.processFrame(
            s,
            c1.getCentroidDistanceToWall(c2, frame.walls.asSlice()),
            c2.getCentroidDistanceToWall(c1, frame.walls.asSlice()),
        );
        self.angle_to_wall.processFrame(
            s,
            c1.getAngleToWall(c2, frame.walls.asSlice()),
            c2.getAngleToWall(c1, frame.walls.asSlice()),
        );
        self.hit_lines_height.processFrame(
            s,
            c1.getHitLinesHeight(frame.floor_z),
            c2.getHitLinesHeight(frame.floor_z),
        );
        self.projectiles_height.processFrame(
            s,
            c1.getProjectilesHeight(frame.floor_z),
            c2.getProjectilesHeight(frame.floor_z),
        );
        self.hurt_cylinders_height.processFrame(
            s,
            c1.getHurtCylindersHeight(frame.floor_z),
            c2.getHurtCylindersHeight(frame.floor_z),
        );
    }

    pub fn update(self: *Self, delta_time: f32) void {
        inline for (@typeInfo(Self).@"struct".field_names) |field_name| {
            @field(self, field_name).update(delta_time);
        }
    }

    pub fn draw(self: *const Self, settings: *const model.DetailsSettings) void {
        const table_flags = imgui.ImGuiTableFlags_RowBg |
            imgui.ImGuiTableFlags_BordersInner |
            imgui.ImGuiTableFlags_PadOuterX |
            imgui.ImGuiTableFlags_Resizable |
            imgui.ImGuiTableFlags_ScrollY;
        const table_size = imgui.igGetContentRegionAvail();
        if (table_size.y < 5) {
            return; // Prevents crash from happening when user makes the child window too small.
        }
        const render_content = imgui.igBeginTable("table", 3, table_flags, table_size, 0);
        if (!render_content) return;
        defer imgui.igEndTable();

        const header_color = imgui.igGetStyle().*.Colors[imgui.ImGuiCol_Header];
        imgui.igPushStyleColor_Vec4(imgui.ImGuiCol_HeaderHovered, header_color);
        imgui.igPushStyleColor_Vec4(imgui.ImGuiCol_HeaderActive, header_color);
        defer imgui.igPopStyleColor(2);

        imgui.igTableSetupScrollFreeze(0, 1);
        imgui.igTableSetupColumn("Property", 0, 0, 0);
        imgui.igTableSetupColumn(getHeaderName(settings.column_1), 0, 0, 0);
        imgui.igTableSetupColumn(getHeaderName(settings.column_2), 0, 0, 0);
        imgui.igTableHeadersRow();

        inline for (@typeInfo(Self).@"struct".field_names) |field_name| {
            if (@field(settings.rows_enabled, field_name)) {
                @field(self, field_name).draw(settings);
            }
        }
    }

    fn getHeaderName(column_setting: model.DetailsSettings.Column) [:0]const u8 {
        return switch (column_setting) {
            .player_1 => "Player 1",
            .player_2 => "Player 2",
            .left_player => "Left Player",
            .right_player => "Right Player",
            .main_player => "Main Player",
            .secondary_player => "Secondary Player",
        };
    }
};

fn Row(
    comptime name: [:0]const u8,
    comptime description: [:0]const u8,
    comptime Type: type,
    comptime empty_value: ?Type,
    comptime drawCellContent: *const fn (value: Type, alpha: f32) void,
) type {
    return struct {
        cell_1: Cell(Type, empty_value, drawCellContent) = .{},
        cell_2: Cell(Type, empty_value, drawCellContent) = .{},

        const Self = @This();
        pub const display_name = name;
        pub const display_description = description;

        pub fn processFrame(
            self: *Self,
            settings: *const model.DetailsSettings,
            value_1: ?Type,
            value_2: ?Type,
        ) void {
            self.cell_1.processFrame(settings, value_1);
            self.cell_2.processFrame(settings, value_2);
        }

        pub fn update(self: *Self, delta_time: f32) void {
            self.cell_1.update(delta_time);
            self.cell_2.update(delta_time);
        }

        pub fn draw(self: Self, settings: *const model.DetailsSettings) void {
            if (imgui.igTableNextColumn()) {
                drawText(name, 1.0);
                if (imgui.igIsItemHovered(0)) {
                    imgui.igSetTooltip(description);
                }
            }
            imgui.igPushID_Str(name);
            defer imgui.igPopID();
            if (imgui.igTableNextColumn()) {
                imgui.igPushID_Str("cell_1");
                defer imgui.igPopID();
                self.cell_1.draw(settings);
            }
            if (imgui.igTableNextColumn()) {
                imgui.igPushID_Str("cell_2");
                defer imgui.igPopID();
                self.cell_2.draw(settings);
            }
        }
    };
}

fn Cell(
    comptime Type: type,
    comptime empty_value: ?Type,
    comptime drawCellContent: *const fn (value: Type, alpha: f32) void,
) type {
    return struct {
        is_currently_present: bool = false,
        last_value: Type = undefined,
        remaining_time: f32 = 0.0,

        const Self = @This();

        pub fn processFrame(self: *Self, settings: *const model.DetailsSettings, value_maybe: ?Type) void {
            if (value_maybe) |value| {
                self.is_currently_present = !std.meta.eql(value_maybe, empty_value);
                if (self.is_currently_present) {
                    self.last_value = value;
                    self.remaining_time = settings.fade_out_duration;
                }
            } else {
                self.is_currently_present = false;
            }
        }

        pub fn update(self: *Self, delta_time: f32) void {
            if (!self.is_currently_present) {
                self.remaining_time = @max(0, self.remaining_time - delta_time);
            }
        }

        pub fn draw(self: Self, settings: *const model.DetailsSettings) void {
            if (self.is_currently_present) {
                drawCellContent(self.last_value, 1.0);
                return;
            }
            if (self.remaining_time <= 0.0) {
                if (empty_value) |value| {
                    drawCellContent(value, settings.fade_out_alpha);
                } else {
                    drawText(empty_value_string, settings.fade_out_alpha);
                }
                return;
            }
            const completion = 1.0 - (self.remaining_time / settings.fade_out_duration);
            const alpha = std.math.lerp(1.0, settings.fade_out_alpha, completion * completion * completion * completion);
            drawCellContent(self.last_value, alpha);
        }
    };
}

const string_buffer_size = 128;
const empty_value_string = "---";
const error_string = "error";

fn drawYesNo(value: bool, alpha: f32) void {
    const text = if (value) "Yes" else "No";
    drawText(text, alpha);
}

const EntityIdName = struct {
    id: u32 = 0,
    name: game.Catalog.Entity.Name = .empty,
};

fn findEntityIdName(
    frame: *const model.Frame,
    id_maybe: ?u32,
    catalog_maybe: ?*const game.Catalog,
    comptime findEntity: fn (catalog: *const game.Catalog, id: u32) ?*const game.Catalog.Entity,
) ?EntityIdName {
    const id = id_maybe orelse return null;
    const frame_game = frame.game orelse return .{ .id = id };
    const host_game: model.Game = switch (build_info.game) {
        .t7 => .t7,
        .t8 => .t8,
    };
    if (frame_game != host_game) {
        return .{ .id = id };
    }
    const catalog = catalog_maybe orelse return .{ .id = id };
    const entity = findEntity(catalog, id) orelse return .{ .id = id };
    return .{ .id = id, .name = entity.name };
}

fn drawEntityIdName(value: EntityIdName, alpha: f32) void {
    var buffer: [string_buffer_size]u8 = undefined;
    const name = value.name.asSlice();
    const text = switch (name.len) {
        0 => std.mem.printSentinel(&buffer, "ID: {}", .{value.id}, 0),
        else => std.mem.printSentinel(&buffer, "{s} (ID: {})", .{ name, value.id }, 0),
    } catch error_string;
    drawText(text, alpha);
}

fn drawU32(value: u32, alpha: f32) void {
    var buffer: [string_buffer_size]u8 = undefined;
    const text = std.mem.printSentinel(&buffer, "{}", .{value}, 0) catch error_string;
    drawText(text, alpha);
}

fn getColumnPlayerId(frame: *const model.Frame, column: model.DetailsSettings.Column) model.PlayerId {
    return switch (column) {
        .player_1 => .player_1,
        .player_2 => .player_2,
        .left_player => frame.left_player_id,
        .right_player => frame.left_player_id.getOther(),
        .main_player => frame.main_player_id,
        .secondary_player => frame.main_player_id.getOther(),
    };
}

fn drawF32(value: f32, alpha: f32) void {
    var buffer: [string_buffer_size]u8 = undefined;
    const text = std.mem.printSentinel(&buffer, "{d:.2}", .{value}, 0) catch error_string;
    drawText(text, alpha);
}

fn drawF32Div100(value: f32, alpha: f32) void {
    drawF32(0.01 * value, alpha);
}

fn drawF32Degrees(value: f32, alpha: f32) void {
    drawF32(std.math.radiansToDegrees(value), alpha);
}

fn drawIronyVersion(value: model.IronyVersion, alpha: f32) void {
    var buffer: [string_buffer_size]u8 = undefined;
    const text = std.mem.printSentinel(&buffer, "{f}", .{value}, 0) catch error_string;
    drawText(text, alpha);
}

fn drawGameVersion(value: model.GameVersion, alpha: f32) void {
    if (value.len == 0) {
        drawText(empty_value_string, alpha);
        return;
    }
    drawText(value.asSlice(), alpha);
}

fn drawPlayerName(value: model.PlayerName, alpha: f32) void {
    if (value.len == 0) {
        drawText(empty_value_string, alpha);
        return;
    }
    drawText(value.asSlice(), alpha);
}

fn drawU32ActualMax(value: model.U32ActualMax, alpha: f32) void {
    var buffer: [string_buffer_size]u8 = @splat(0);
    var writer = std.Io.Writer.fixed(&buffer);
    if (value.actual) |actual| {
        writer.print("{}", .{actual}) catch {};
    } else {
        writer.writeAll(empty_value_string) catch {};
    }
    writer.writeAll(" (") catch {};
    if (value.max) |max| {
        writer.print("{}", .{max}) catch {};
    } else {
        writer.writeAll(empty_value_string) catch {};
    }
    writer.writeByte(')') catch {};
    if (writer.end >= buffer.len - 1) {
        drawText(error_string, alpha);
        return;
    }
    drawText(buffer[0..writer.end :0], alpha);
}

fn drawU32ActualMinMax(value: model.U32ActualMinMax, alpha: f32) void {
    var buffer: [string_buffer_size]u8 = @splat(0);
    var writer = std.Io.Writer.fixed(&buffer);
    if (value.actual) |actual| {
        writer.print("{}", .{actual}) catch {};
    } else {
        writer.writeAll(empty_value_string) catch {};
    }
    writer.writeAll(" (") catch {};
    if (value.min) |min| {
        writer.print("{}", .{min}) catch {};
    } else {
        writer.writeAll(empty_value_string) catch {};
    }
    writer.writeAll(" - ") catch {};
    if (value.max) |max| {
        writer.print("{}", .{max}) catch {};
    } else {
        writer.writeAll(empty_value_string) catch {};
    }
    writer.writeByte(')') catch {};
    if (writer.end >= buffer.len - 1) {
        drawText(error_string, alpha);
        return;
    }
    drawText(buffer[0..writer.end :0], alpha);
}

fn drawI32ActualMinMax(value: model.I32ActualMinMax, alpha: f32) void {
    var buffer: [string_buffer_size]u8 = @splat(0);
    var writer = std.Io.Writer.fixed(&buffer);
    if (value.actual) |actual| {
        if (actual > 0) {
            writer.writeByte('+') catch {};
        }
        writer.print("{}", .{actual}) catch {};
    } else {
        writer.writeAll(empty_value_string) catch {};
    }
    writer.writeAll(" (") catch {};
    if (value.min) |min| {
        if (min > 0) {
            writer.writeByte('+') catch {};
        }
        writer.print("{}", .{min}) catch {};
    } else {
        writer.writeAll(empty_value_string) catch {};
    }
    writer.writeAll(", ") catch {};
    if (value.max) |max| {
        if (max > 0) {
            writer.writeByte('+') catch {};
        }
        writer.print("{}", .{max}) catch {};
    } else {
        writer.writeAll(empty_value_string) catch {};
    }
    writer.writeByte(')') catch {};
    if (writer.end >= buffer.len - 1) {
        drawText(error_string, alpha);
        return;
    }
    drawText(buffer[0..writer.end :0], alpha);
}

fn drawF32MinMax(value: model.F32MinMax, alpha: f32) void {
    var buffer: [string_buffer_size]u8 = @splat(0);
    var writer = std.Io.Writer.fixed(&buffer);
    if (value.min) |min| {
        writer.print("{d:.2}", .{min}) catch {};
    } else {
        writer.writeAll(empty_value_string) catch {};
    }
    writer.writeAll(" - ") catch {};
    if (value.max) |max| {
        writer.print("{d:.2}", .{max}) catch {};
    } else {
        writer.writeAll(empty_value_string) catch {};
    }
    if (writer.end >= buffer.len - 1) {
        drawText(error_string, alpha);
        return;
    }
    drawText(buffer[0..writer.end :0], alpha);
}

fn drawGame(value: model.Game, alpha: f32) void {
    const text = switch (value) {
        .t7 => "T7",
        .t8 => "T8",
    };
    drawText(text, alpha);
}

fn drawSource(value: model.Source, alpha: f32) void {
    const text = switch (value) {
        .practice => "Practice",
        .live_game => "Live Game",
        .replay_loading => "Replay Loading",
        .replay_playback => "Replay Playback",
    };
    drawText(text, alpha);
}

fn drawMatchPhase(value: model.MatchPhase, alpha: f32) void {
    const text = switch (value) {
        .not_in_a_match => "Not In Match",
        .intro => "Intro",
        .outro => "Outro",
        .round_start => "Round Start",
        .round_end => "Round End",
        .mid_round => "Mid Round",
        .in_between_rounds => "In Between Rounds",
    };
    drawText(text, alpha);
}

fn drawMovePhase(value: model.MovePhase, alpha: f32) void {
    const text = switch (value) {
        .neutral => "Neutral",
        .start_up => "Start Up",
        .active => "Active",
        .active_recovery => "Active Recovery",
        .recovery => "Recovery",
    };
    drawText(text, alpha);
}

fn drawAttackType(value: model.AttackType, alpha: f32) void {
    const text = switch (value) {
        .not_attack => empty_value_string,
        .high => "High",
        .mid => "Mid",
        .low => "Low",
        .special_low => "Special Low",
        .unblockable_high => "Unblockable High",
        .unblockable_mid => "Unblockable Mid",
        .unblockable_low => "Unblockable Low",
        .throw => "Throw",
        .projectile => "Projectile",
        .antiair_only => "Anti-Air Only",
    };
    drawText(text, alpha);
}

fn drawHitOutcome(value: model.HitOutcome, alpha: f32) void {
    const text = switch (value) {
        .none => empty_value_string,
        .blocked_standing => "Blocked Standing",
        .blocked_crouching => "Blocked Crouching",
        .juggle => "Juggle",
        .screw => "Screw",
        .grounded_face_down => "Grounded Face Down",
        .grounded_face_up => "Grounded Face Up",
        .counter_hit_standing => "Counter Hit Standing",
        .counter_hit_crouching => "Counter Hit Crouching",
        .normal_hit_standing => "Normal Hit Standing",
        .normal_hit_crouching => "Normal Hit Crouching",
        .normal_hit_standing_left => "Normal Hit Standing Left",
        .normal_hit_crouching_left => "Normal Hit Crouching Left",
        .normal_hit_standing_back => "Normal Hit Standing Back",
        .normal_hit_crouching_back => "Normal Hit Crouching Back",
        .normal_hit_standing_right => "Normal Hit Standing Right",
        .normal_hit_crouching_right => "Normal Hit Crouching Right",
    };
    drawText(text, alpha);
}

fn drawPosture(value: model.Posture, alpha: f32) void {
    const text = switch (value) {
        .standing => "Standing",
        .crouching => "Crouching",
        .downed_face_up => "Downed Face Up",
        .downed_face_down => "Downed Face Down",
        .airborne => "Airborne",
    };
    drawText(text, alpha);
}

fn drawBlocking(value: model.Blocking, alpha: f32) void {
    const text = switch (value) {
        .not_blocking => "Not",
        .neutral_blocking_mids => "Neutral Mids",
        .fully_blocking_mids => "Fully Mids",
        .neutral_blocking_lows => "Neutral Lows",
        .fully_blocking_lows => "Fully Lows",
    };
    drawText(text, alpha);
}

fn drawThrowEscapePhase(value: model.ThrowEscapePhase, alpha: f32) void {
    const text = switch (value) {
        .in_escape_window => "In Escape Window",
        .escape_success => "Escape Success",
        .escape_fail => "Escape Fail",
    };
    drawText(text, alpha);
}

fn drawThrowEscapeInputMode(value: model.ThrowEscapeInputMode, alpha: f32) void {
    const text = switch (value) {
        .press => "Press",
        .hold => "Hold",
    };
    drawText(text, alpha);
}

fn drawThrowEscapeInput(value: model.ThrowEscapeInput, alpha: f32) void {
    const text = switch (value) {
        .none => empty_value_string,
        .one => "1",
        .two => "2",
        .one_plus_two => "1+2",
    };
    drawText(text, alpha);
}

fn drawThrowEscapeTiming(value: model.ThrowEscapeTiming, alpha: f32) void {
    const text = switch (value) {
        .on_time => "On Time",
        .late => "Late",
    };
    drawText(text, alpha);
}

fn drawThrowEscapeInputs(value: model.ThrowEscapeInputs, alpha: f32) void {
    var buffer: [string_buffer_size]u8 = @splat(0);
    var writer = std.Io.Writer.fixed(&buffer);
    var is_first = true;
    if (value.one) {
        if (!is_first) {
            writer.writeAll(" or ") catch {};
        }
        writer.writeByte('1') catch {};
        is_first = false;
    }
    if (value.two) {
        if (!is_first) {
            writer.writeAll(" or ") catch {};
        }
        writer.writeByte('2') catch {};
        is_first = false;
    }
    if (value.one_plus_two) {
        if (!is_first) {
            writer.writeAll(" or ") catch {};
        }
        writer.writeAll("1+2") catch {};
        is_first = false;
    }
    if (writer.end == 0) {
        drawText(empty_value_string, alpha);
    } else if (writer.end >= buffer.len - 1) {
        drawText(error_string, alpha);
    } else {
        drawText(buffer[0..writer.end :0], alpha);
    }
}

fn drawCrushing(value: model.Crushing, alpha: f32) void {
    var buffer: [string_buffer_size]u8 = @splat(0);
    var writer = std.Io.Writer.fixed(&buffer);
    var is_first = true;
    if (value.invincibility) {
        if (!is_first) {
            writer.writeAll(", ") catch {};
        }
        writer.writeAll("Everything") catch {};
        is_first = false;
    } else {
        if (value.high_crushing) {
            if (!is_first) {
                writer.writeAll(", ") catch {};
            }
            writer.writeAll("Highs") catch {};
            is_first = false;
        }
        if (value.unblockable_high_crushing) {
            if (!is_first) {
                writer.writeAll(", ") catch {};
            }
            writer.writeAll("UB Highs") catch {};
            is_first = false;
        }
        if (value.low_crushing) {
            if (!is_first) {
                writer.writeAll(", ") catch {};
            }
            writer.writeAll("Lows") catch {};
            is_first = false;
        }
        if (value.anti_air_only_crushing) {
            if (!is_first) {
                writer.writeAll(", ") catch {};
            }
            writer.writeAll("Anti-Airs") catch {};
            is_first = false;
        }
    }
    if (value.power_crushing) {
        if (!is_first) {
            writer.writeAll(", ") catch {};
        }
        writer.writeAll("Power-Crushing") catch {};
        is_first = false;
    }
    if (writer.end == 0) {
        drawText(empty_value_string, alpha);
    } else if (writer.end >= buffer.len - 1) {
        drawText(error_string, alpha);
    } else {
        drawText(buffer[0..writer.end :0], alpha);
    }
}

fn drawRealignmentMode(value: model.Realignment, alpha: f32) void {
    const text = switch (value) {
        .none => "None",
        .face_movement => "Face Movement",
        .post_active => "Post Active",
        .finished => "Finished",
        .standard => "Standard",
        .standard_with_movement => "Standard With Movement",
        .standard_half => "Standard Half",
        .standard_back => "Standard Back",
        .standard_half_back => "Standard Half Back",
        .slow => "Slow",
        .slow_plus => "Slow Plus",
        .gradual_front_or_back_5 => "Gradual Front Or Back 5",
        .gradual_front_or_back_10 => "Gradual Front Or Back 10",
        .gradual_front_or_back_10_with_budget => "Gradual Front Or Back 10 With Budget",
        .gradual_12 => "Gradual 12",
        .gradual_front_or_back_8_with_movement_far => "Gradual Front Or Back 8 With Movement Far",
        .homing_front_or_back_with_movement => "Homing Front Or Back With Movement",
        .homing => "Homing",
        .arc_front_or_back_25 => "Arc Front Or Back 25",
        .proportional_1_40th => "Proportional 1/40th",
        .proportional_1_30th => "Proportional 1/30th",
        .proportional_1_20th => "Proportional 1/20th",
        .proportional_1_10th => "Proportional 1/10th",
        .proportional_1_5th => "Proportional 1/5th",
        .proportional_by_distance => "Proportional By Distance",
        .proportional_offset_1_40th => "Proportional Offset 1/40th",
        .proportional_offset_1_30th => "Proportional Offset 1/30th",
        .proportional_offset_1_20th => "Proportional Offset 1/20th",
        .proportional_offset_1_10th => "Proportional Offset 1/10th",
        .proportional_offset_1_5th => "Proportional Offset 1/5th",
        .proportional_offset_by_distance => "Proportional Offset By Distance",
        .one_sided_left => "One-Sided Left",
        .one_sided_right => "One-Sided Right",
        .capped_3_tracks_side_movement => "Capped 3 Tracks Side Movement",
        .capped_4_tracks_side_movement => "Capped 4 Tracks Side Movement",
        .capped_7_tracks_side_movement => "Capped 7 Tracks Side Movement",
        .capped_14_tracks_side_movement => "Capped 14 Tracks Side Movement",
        .capped_23_tracks_side_movement => "Capped 23 Tracks Side Movement",
        .capped_3 => "Capped 3",
        .capped_4 => "Capped 4",
        .capped_7 => "Capped 7",
        .capped_14 => "Capped 14",
        .capped_23 => "Capped 23",
        .capped_3_with_movement_tracks_side_movement => "Capped 3 With Movement Tracks Side Movement",
        .capped_4_with_movement_tracks_side_movement => "Capped 4 With Movement Tracks Side Movement",
        .capped_7_with_movement_tracks_side_movement => "Capped 7 With Movement Tracks Side Movement",
        .capped_14_with_movement_tracks_side_movement => "Capped 14 With Movement Tracks Side Movement",
        .capped_23_with_movement_tracks_side_movement => "Capped 23 With Movement Tracks Side Movement",
        .capped_3_with_movement => "Capped 3 With Movement",
        .capped_4_with_movement => "Capped 4 With Movement",
        .capped_7_with_movement => "Capped 7 With Movement",
        .capped_14_with_movement => "Capped 14 With Movement",
        .capped_23_with_movement => "Capped 23 With Movement",
        .face_world_origin => "Face World Origin",
    };
    drawText(text, alpha);
}

fn drawRealignmentSpeed(value: model.RealignmentSpeed, alpha: f32) void {
    const degrees = struct {
        fn call(radians: f32) f32 {
            return @round(10 * std.math.radiansToDegrees(radians)) / 10;
        }
    }.call;
    var buffer: [string_buffer_size]u8 = @splat(0);
    var writer = std.Io.Writer.fixed(&buffer);
    switch (value) {
        .none => writer.writeAll("None") catch {},
        .instant => writer.writeAll("Instant") catch {},
        .spread_to_active => |speed| {
            writer.print("Spread To Active (Max {d}°", .{degrees(speed.early_max)}) catch {};
            if (speed.late_max != speed.early_max) {
                writer.print(" For {}f, Then {d}°", .{ speed.early_ticks, degrees(speed.late_max) }) catch {};
            }
            if (speed.airborne_max) |airborne_max| {
                writer.print(", Airborne {d}°", .{degrees(airborne_max)}) catch {};
            }
            writer.writeByte(')') catch {};
        },
        .fraction => |divisor| writer.print("Fraction (1/{})", .{divisor}) catch {},
        .fraction_by_distance => writer.writeAll("Fraction (By Distance)") catch {},
        .gradual => |speed| {
            writer.print("Gradual (Max {d}°, ", .{degrees(speed.max)}) catch {};
            switch (speed.ramp) {
                .frames => |frames| writer.print("Over {}f)", .{frames}) catch {},
                .move => writer.writeAll("Over Move)") catch {},
                .airborne_end_or_move => writer.writeAll("Over Airborne End Or Move)") catch {},
            }
        },
        .spread_over_recovery => writer.writeAll("Spread Over Recovery") catch {},
    }
    if (writer.end >= buffer.len - 1) {
        drawText(error_string, alpha);
    } else {
        drawText(buffer[0..writer.end :0], alpha);
    }
}

const RealignmentTargetWithOffset = struct {
    target: model.RealignmentTarget,
    offset: f32,

    fn fromRealignment(realignment: model.Realignment) RealignmentTargetWithOffset {
        return .{ .target = realignment.getTarget(), .offset = realignment.getTargetOffset() };
    }
};

fn drawRealignmentTarget(value: RealignmentTargetWithOffset, alpha: f32) void {
    const target = switch (value.target) {
        .none => "None",
        .opponent => "Opponent",
        .movement => "Movement",
        .world_origin => "World Origin",
    };
    if (value.offset == 0) {
        drawText(target, alpha);
        return;
    }
    const sign: u8 = if (value.offset > 0) '+' else '-';
    const degrees = @round(10 * std.math.radiansToDegrees(@abs(value.offset))) / 10;
    var buffer: [string_buffer_size]u8 = undefined;
    const text = std.mem.printSentinel(&buffer, "{s} ({c}{d}° Offset)", .{ target, sign, degrees }, 0) catch error_string;
    drawText(text, alpha);
}

fn drawRealignmentFacing(value: model.RealignmentFacing, alpha: f32) void {
    const text = switch (value) {
        .none => "None",
        .front => "Front",
        .back => "Back",
        .front_or_back => "Front Or Back",
    };
    drawText(text, alpha);
}

fn drawRealignmentTurns(value: model.RealignmentTurns, alpha: f32) void {
    const text = switch (value) {
        .nothing => "Nothing",
        .body => "Body",
        .body_and_movement => "Body And Movement",
    };
    drawText(text, alpha);
}

fn drawRealignmentSideMovementReaction(value: model.RealignmentSideMovementReaction, alpha: f32) void {
    const text = switch (value) {
        .none => "None",
        .fixed_turn => "Fixed Turn",
        .early_fixed_turn => "Early Fixed Turn",
        .pause => "Pause",
    };
    drawText(text, alpha);
}

fn drawRealignmentEnd(value: model.RealignmentEnd, alpha: f32) void {
    const text = switch (value) {
        .move_end => "Move End",
        .at_active => "At Active",
        .at_active_plus_3 => "3 Frames After Active",
        .opponent_moves_left => "Opponent Moves Left",
        .opponent_moves_right => "Opponent Moves Right",
    };
    drawText(text, alpha);
}

fn drawRealignmentBudget(value: model.RealignmentBudget, alpha: f32) void {
    var buffer: [string_buffer_size]u8 = undefined;
    const text = std.mem.printSentinel(&buffer, "{d:.2} / {d:.2}", .{
        std.math.radiansToDegrees(value.used),
        std.math.radiansToDegrees(value.limit),
    }, 0) catch error_string;
    drawText(text, alpha);
}

fn drawFixedTurn(value: model.FixedTurn, alpha: f32) void {
    switch (value) {
        .none => drawText("None", alpha),
        .ongoing => |ongoing| {
            var buffer: [string_buffer_size]u8 = undefined;
            const text = std.mem.printSentinel(&buffer, "{d:.2} ({d}f Left)", .{
                std.math.radiansToDegrees(ongoing.speed),
                @round(100 * ongoing.remaining_frames) / 100,
            }, 0) catch error_string;
            drawText(text, alpha);
        },
    }
}

const StartingSideMovement = struct {
    frames_left: u32,
    cooldown: ?u32,

    fn fromPlayer(player: *const model.Player) ?StartingSideMovement {
        const frames_left = player.starting_side_movement_frames_left orelse return null;
        return .{ .frames_left = frames_left, .cooldown = player.starting_side_movement_cooldown };
    }
};

fn drawStartingSideMovement(value: StartingSideMovement, alpha: f32) void {
    var buffer: [string_buffer_size]u8 = undefined;
    const text = switch (value.frames_left) {
        0 => switch (value.cooldown orelse 0) {
            0 => "No",
            else => |cooldown| std.mem.printSentinel(&buffer, "No ({}f Cooldown)", .{cooldown}, 0) catch error_string,
        },
        else => |frames_left| std.mem.printSentinel(&buffer, "Yes ({}f Left)", .{frames_left}, 0) catch error_string,
    };
    drawText(text, alpha);
}

fn drawFixedTurnEffect(value: model.FixedTurnEffect, alpha: f32) void {
    const text = switch (value) {
        .none => "None",
        .sole => "Sole",
        .combined => "Combined",
        .overridden => "Overridden",
    };
    drawText(text, alpha);
}

fn drawInput(value: model.Input, alpha: f32) void {
    var buffer: [string_buffer_size]u8 = @splat(0);
    const text = std.mem.printSentinel(&buffer, "{f}", .{value}, 0) catch error_string;
    if (text.len > 0) {
        drawText(text, alpha);
    } else {
        drawText(empty_value_string, alpha);
    }
}

fn drawRage(value: model.Rage, alpha: f32) void {
    const text = switch (value) {
        .available => "Available",
        .activated => "Activated",
        .used_up => "Used Up",
    };
    drawText(text, alpha);
}

fn drawHeat(value: model.Heat, alpha: f32) void {
    const text = switch (value) {
        .available => "Available",
        .activated => |activated| {
            const percent = activated.gauge * 100;
            var buffer: [string_buffer_size]u8 = undefined;
            const text = std.mem.printSentinel(&buffer, "Activated: {d:.1}%", .{percent}, 0) catch error_string;
            drawText(text, alpha);
            return;
        },
        .used_up => "Used Up",
    };
    drawText(text, alpha);
}

fn drawText(text: [:0]const u8, alpha: f32) void {
    const color = imgui.ImVec4{
        .x = 1,
        .y = 1,
        .z = 1,
        .w = alpha,
    };
    imgui.igTextColored(color, "%s", text.ptr);

    const rect = imgui.ImRect{
        .Min = imgui.igGetItemRectMin(),
        .Max = imgui.igGetItemRectMax(),
    };
    _ = imgui.igItemAdd(rect, imgui.igGetID_Str(text), null, imgui.ImGuiItemFlags_NoNav);

    const cell_hovered = imgui.igTableGetHoveredColumn() == imgui.igTableGetColumnIndex() and
        imgui.igTableGetHoveredRow() == imgui.igTableGetRowIndex();
    const mouse_clicked = imgui.igIsMouseClicked_Bool(imgui.ImGuiMouseButton_Left, false);
    if (cell_hovered and mouse_clicked) {
        imgui.igSetClipboardText(text);
        sdk.ui.toasts.send(.info, null, "Copied to clipboard: {s}", .{text});
    }

    if (builtin.is_test) {
        imgui.teItemAdd(imgui.igGetCurrentContext(), imgui.igGetID_Str(text), &rect, null);
    }
}

const testing = std.testing;

test "should draw correct table headers based on settings" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table");
            try ctx.expectItemExists("$$0/Property");

            settings.column_1 = .player_1;
            settings.column_2 = .player_2;
            ctx.yield(1);
            try ctx.expectItemExists("$$1/Player 1");
            try ctx.expectItemExists("$$2/Player 2");

            settings.column_1 = .player_2;
            settings.column_2 = .player_1;
            ctx.yield(1);
            try ctx.expectItemExists("$$1/Player 2");
            try ctx.expectItemExists("$$2/Player 1");

            settings.column_1 = .left_player;
            settings.column_2 = .right_player;
            ctx.yield(1);
            try ctx.expectItemExists("$$1/Left Player");
            try ctx.expectItemExists("$$2/Right Player");

            settings.column_1 = .right_player;
            settings.column_2 = .left_player;
            ctx.yield(1);
            try ctx.expectItemExists("$$1/Right Player");
            try ctx.expectItemExists("$$2/Left Player");

            settings.column_1 = .main_player;
            settings.column_2 = .secondary_player;
            ctx.yield(1);
            try ctx.expectItemExists("$$1/Main Player");
            try ctx.expectItemExists("$$2/Secondary Player");

            settings.column_1 = .secondary_player;
            settings.column_2 = .main_player;
            ctx.yield(1);
            try ctx.expectItemExists("$$1/Secondary Player");
            try ctx.expectItemExists("$$2/Main Player");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw data in correct columns based on settings" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const frame = model.Frame{
                .players = .{
                    .{ .animation_frame = 1 },
                    .{ .animation_frame = 2 },
                },
                .left_player_id = .player_2,
                .main_player_id = .player_1,
            };
            ctx.setRef("Window/table/Animation Frame");

            settings.column_1 = .player_1;
            settings.column_2 = .player_2;
            details.processFrame(&settings, &frame, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1");
            try ctx.expectItemExists("cell_2/2");

            settings.column_1 = .player_2;
            settings.column_2 = .player_1;
            details.processFrame(&settings, &frame, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/2");
            try ctx.expectItemExists("cell_2/1");

            settings.column_1 = .left_player;
            settings.column_2 = .right_player;
            details.processFrame(&settings, &frame, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/2");
            try ctx.expectItemExists("cell_2/1");

            settings.column_1 = .right_player;
            settings.column_2 = .left_player;
            details.processFrame(&settings, &frame, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1");
            try ctx.expectItemExists("cell_2/2");

            settings.column_1 = .main_player;
            settings.column_2 = .secondary_player;
            details.processFrame(&settings, &frame, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1");
            try ctx.expectItemExists("cell_2/2");

            settings.column_1 = .secondary_player;
            settings.column_2 = .main_player;
            details.processFrame(&settings, &frame, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/2");
            try ctx.expectItemExists("cell_2/1");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should put text into clipboard when clicking text" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
            sdk.ui.toasts.draw();
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const frame = model.Frame{
                .players = .{
                    .{ .animation_frame = 1 },
                    .{ .animation_frame = 2 },
                },
                .left_player_id = .player_2,
                .main_player_id = .player_1,
            };
            details.processFrame(&settings, &frame, null, null);
            sdk.ui.toasts.update(100);
            ctx.setRef("Window/table");

            ctx.itemClick("Animation Frame", imgui.ImGuiMouseButton_Left, imgui.ImGuiTestOpFlags_NoCheckHoveredId);
            try ctx.expectClipboardText("Animation Frame");
            try ctx.expectItemExists("//toast-0/Copied to clipboard: Animation Frame");
            sdk.ui.toasts.update(100);

            ctx.itemClick(
                "Animation Frame/cell_1/1",
                imgui.ImGuiMouseButton_Left,
                imgui.ImGuiTestOpFlags_NoCheckHoveredId,
            );
            try ctx.expectClipboardText("1");
            try ctx.expectItemExists("//toast-0/Copied to clipboard: 1");
            sdk.ui.toasts.update(100);

            ctx.itemClick(
                "Animation Frame/cell_2/2",
                imgui.ImGuiMouseButton_Left,
                imgui.ImGuiTestOpFlags_NoCheckHoveredId,
            );
            try ctx.expectClipboardText("2");
            try ctx.expectItemExists("//toast-0/Copied to clipboard: 2");
            sdk.ui.toasts.update(100);
        }
    };
    sdk.ui.toasts.setIo(testing.io);
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should slowly fade out from last present value to null or empty value" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Attack Type");

            details.processFrame(&settings, &.{ .players = .{
                .{ .attack_type = .high },
                .{ .attack_type = .mid },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/High");
            try ctx.expectItemExists("cell_2/Mid");

            details.processFrame(&settings, &.{ .players = .{
                .{ .attack_type = null },
                .{ .attack_type = .not_attack },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/High");
            try ctx.expectItemExists("cell_2/Mid");

            details.update(0.9 * settings.fade_out_duration);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/High");
            try ctx.expectItemExists("cell_2/Mid");

            details.update(0.2 * settings.fade_out_duration);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should not draw row when row is disabled in settings" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");

            details.processFrame(&settings, &.{ .players = .{
                .{ .attack_type = .high },
                .{ .attack_type = .mid },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("table/Attack Type");
            try ctx.expectItemExists("table/Attack Type/cell_1/High");
            try ctx.expectItemExists("table/Attack Type/cell_2/Mid");

            settings.rows_enabled.attack_type = false;
            ctx.yield(3); // No idea why yield(1) is not enough.
            try ctx.expectItemNotExists("table/Attack Type");
            try ctx.expectItemNotExists("table/Attack Type/cell_1/High");
            try ctx.expectItemNotExists("table/Attack Type/cell_2/Mid");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw irony version correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Irony Version");

            details.processFrame(&settings, &.{ .irony_version = null }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .irony_version = .comptimeParse("1.23.45") }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1.23.45");
            try ctx.expectItemExists("cell_2/1.23.45");

            details.processFrame(&settings, &.{ .irony_version = .comptimeParse("98.76.54-SNAPSHOT") }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/98.76.54-SNAPSHOT");
            try ctx.expectItemExists("cell_2/98.76.54-SNAPSHOT");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw game correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Game");

            details.processFrame(&settings, &.{ .game = null }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .game = .t7 }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/T7");
            try ctx.expectItemExists("cell_2/T7");

            details.processFrame(&settings, &.{ .game = .t8 }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/T8");
            try ctx.expectItemExists("cell_2/T8");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw game version correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Game Version");

            details.processFrame(&settings, &.{ .game_version = .empty }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .game_version = .fromSliceTrimmed("12.34.56") }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/12.34.56");
            try ctx.expectItemExists("cell_2/12.34.56");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw source correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Source");

            details.processFrame(&settings, &.{ .source = null }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .source = .practice }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Practice");
            try ctx.expectItemExists("cell_2/Practice");

            details.processFrame(&settings, &.{ .source = .live_game }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Live Game");
            try ctx.expectItemExists("cell_2/Live Game");

            details.processFrame(&settings, &.{ .source = .replay_loading }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Replay Loading");
            try ctx.expectItemExists("cell_2/Replay Loading");

            details.processFrame(&settings, &.{ .source = .replay_playback }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Replay Playback");
            try ctx.expectItemExists("cell_2/Replay Playback");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw match phase correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Match Phase");

            details.processFrame(&settings, &.{ .match_phase = null }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .match_phase = .not_in_a_match }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Not In Match");
            try ctx.expectItemExists("cell_2/Not In Match");

            details.processFrame(&settings, &.{ .match_phase = .intro }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Intro");
            try ctx.expectItemExists("cell_2/Intro");

            details.processFrame(&settings, &.{ .match_phase = .outro }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Outro");
            try ctx.expectItemExists("cell_2/Outro");

            details.processFrame(&settings, &.{ .match_phase = .round_start }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Round Start");
            try ctx.expectItemExists("cell_2/Round Start");

            details.processFrame(&settings, &.{ .match_phase = .round_end }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Round End");
            try ctx.expectItemExists("cell_2/Round End");

            details.processFrame(&settings, &.{ .match_phase = .mid_round }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Mid Round");
            try ctx.expectItemExists("cell_2/Mid Round");

            details.processFrame(&settings, &.{ .match_phase = .in_between_rounds }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/In Between Rounds");
            try ctx.expectItemExists("cell_2/In Between Rounds");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw frames since round start correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Since Round Start");

            details.processFrame(&settings, &.{ .frames_since_round_start = null }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .frames_since_round_start = 0 }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/0");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .frames_since_round_start = 123 }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/123");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw frames left in round correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Frames Left In Round");

            details.processFrame(&settings, &.{ .frames_left_in_round = null }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .frames_left_in_round = 0 }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/0");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .frames_left_in_round = 123 }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/123");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw stage correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Stage");
            var stages = game.Catalog.Entities.empty;
            try stages.append(.{ .id = 1, .name = .fromSliceTrimmed("STAGE 1"), .kind = .regular });
            try stages.append(.{ .id = 2, .name = .empty, .kind = .special });
            const catalog = game.Catalog{ .stages = stages };

            details.processFrame(&settings, &.{ .game = .t8, .stage_id = null }, null, &catalog);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .game = .t8, .stage_id = 1 }, null, &catalog);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/STAGE 1 (ID: 1)");
            try ctx.expectItemExists("cell_2/STAGE 1 (ID: 1)");

            details.processFrame(&settings, &.{ .game = .t8, .stage_id = 2 }, null, &catalog);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/ID: 2");
            try ctx.expectItemExists("cell_2/ID: 2");

            details.processFrame(&settings, &.{ .game = .t8, .stage_id = 3 }, null, &catalog);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/ID: 3");
            try ctx.expectItemExists("cell_2/ID: 3");

            details.processFrame(&settings, &.{ .game = .t7, .stage_id = 1 }, null, &catalog);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/ID: 1");
            try ctx.expectItemExists("cell_2/ID: 1");

            details.processFrame(&settings, &.{ .game = null, .stage_id = 1 }, null, &catalog);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/ID: 1");
            try ctx.expectItemExists("cell_2/ID: 1");

            details.processFrame(&settings, &.{ .game = .t8, .stage_id = 1 }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/ID: 1");
            try ctx.expectItemExists("cell_2/ID: 1");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw player name correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Player Name");

            details.processFrame(&settings, &.{ .players = .{
                .{ .name = .empty },
                .{ .name = .fromArray("Player Name".*) },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/Player Name");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw rounds won correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Rounds Won");

            details.processFrame(&settings, &.{ .players = .{
                .{ .rounds_won = null },
                .{ .rounds_won = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .players = .{
                .{ .rounds_won = 123 },
                .{ .rounds_won = 456 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/456");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw rounds needed to win correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Rounds Needed To Win");

            details.processFrame(&settings, &.{ .rounds_needed_to_win = null }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .rounds_needed_to_win = 0 }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/0");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .rounds_needed_to_win = 123 }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/123");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw health correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Health");

            details.processFrame(&settings, &.{ .players = .{
                .{ .health = null },
                .{ .health = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .players = .{
                .{ .health = 123 },
                .{ .health = 456 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/456");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw recoverable health correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Recoverable Health");

            details.processFrame(&settings, &.{ .players = .{
                .{ .health = null, .health_recover_limit = null },
                .{ .health = 100, .health_recover_limit = 100 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .players = .{
                .{ .health = 100, .health_recover_limit = 223 },
                .{ .health = 100, .health_recover_limit = 556 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/456");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw health recover limit correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Health Recover Limit");

            details.processFrame(&settings, &.{ .players = .{
                .{ .health_recover_limit = null },
                .{ .health_recover_limit = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .players = .{
                .{ .health_recover_limit = 123 },
                .{ .health_recover_limit = 456 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/456");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw max health correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Max Health");

            details.processFrame(&settings, &.{ .players = .{
                .{ .max_health = null },
                .{ .max_health = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .players = .{
                .{ .max_health = 123 },
                .{ .max_health = 456 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/456");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw rage correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Rage");

            details.processFrame(&settings, &.{ .players = .{
                .{ .rage = null },
                .{ .rage = .available },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/Available");

            details.processFrame(&settings, &.{ .players = .{
                .{ .rage = .activated },
                .{ .rage = .used_up },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Activated");
            try ctx.expectItemExists("cell_2/Used Up");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw heat correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Heat");

            details.processFrame(&settings, &.{ .players = .{
                .{ .heat = null },
                .{ .heat = .available },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/Available");

            details.processFrame(&settings, &.{ .players = .{
                .{ .heat = .{ .activated = .{ .gauge = 0.1234567 } } },
                .{ .heat = .used_up },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Activated: 12.3%");
            try ctx.expectItemExists("cell_2/Used Up");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw character correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Character");
            var characters = game.Catalog.Entities.empty;
            try characters.append(.{ .id = 0, .name = .fromSliceTrimmed("CHARACTER 1"), .kind = .regular });
            try characters.append(.{ .id = 5, .name = .empty, .kind = .special });
            const catalog = game.Catalog{ .characters = characters };

            details.processFrame(&settings, &.{ .game = .t8, .players = .{
                .{ .character_id = null },
                .{ .character_id = 0 },
            } }, null, &catalog);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/CHARACTER 1 (ID: 0)");

            details.processFrame(&settings, &.{ .game = .t8, .players = .{
                .{ .character_id = 5 },
                .{ .character_id = 9 },
            } }, null, &catalog);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/ID: 5");
            try ctx.expectItemExists("cell_2/ID: 9");

            details.processFrame(&settings, &.{ .game = .t7, .players = .{
                .{ .character_id = 0 },
                .{ .character_id = 0 },
            } }, null, &catalog);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/ID: 0");
            try ctx.expectItemExists("cell_2/ID: 0");

            details.processFrame(&settings, &.{ .game = null, .players = .{
                .{ .character_id = 0 },
                .{ .character_id = 0 },
            } }, null, &catalog);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/ID: 0");
            try ctx.expectItemExists("cell_2/ID: 0");

            details.processFrame(&settings, &.{ .game = .t8, .players = .{
                .{ .character_id = 0 },
                .{ .character_id = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/ID: 0");
            try ctx.expectItemExists("cell_2/ID: 0");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw animation ID correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Animation ID");

            details.processFrame(&settings, &.{ .players = .{
                .{ .animation_id = null },
                .{ .animation_id = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .players = .{
                .{ .animation_id = 123 },
                .{ .animation_id = 456 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/456");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw animation frame correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Animation Frame");

            details.processFrame(&settings, &.{ .players = .{
                .{ .animation_frame = null },
                .{ .animation_frame = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .players = .{
                .{ .animation_frame = 123 },
                .{ .animation_frame = 456 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/456");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw animation total frames correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Animation Total Frames");

            details.processFrame(&settings, &.{ .players = .{
                .{ .animation_total_frames = null },
                .{ .animation_total_frames = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .players = .{
                .{ .animation_total_frames = 123 },
                .{ .animation_total_frames = 456 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/456");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw animation length correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Animation Length");

            details.processFrame(&settings, &.{ .players = .{
                .{ .animation_length = null },
                .{ .animation_length = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .players = .{
                .{ .animation_length = 123 },
                .{ .animation_length = 456 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/456");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw move phase correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Move Phase");

            details.processFrame(&settings, &.{ .players = .{
                .{ .move_phase = null },
                .{ .move_phase = .neutral },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/Neutral");

            details.processFrame(&settings, &.{ .players = .{
                .{ .move_phase = .start_up },
                .{ .move_phase = .active },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Start Up");
            try ctx.expectItemExists("cell_2/Active");

            details.processFrame(&settings, &.{ .players = .{
                .{ .move_phase = .active_recovery },
                .{ .move_phase = .recovery },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Active Recovery");
            try ctx.expectItemExists("cell_2/Recovery");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw move frame correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Move Frame");

            details.processFrame(&settings, &.{ .players = .{
                .{ .animation_frame = null, .animation_to_move_delta = null },
                .{ .animation_frame = 0, .animation_to_move_delta = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .players = .{
                .{ .animation_frame = 123, .animation_to_move_delta = 0 },
                .{ .animation_frame = 456, .animation_to_move_delta = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/456");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw startup frames correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Startup Frames");

            details.processFrame(&settings, &.{ .players = .{
                .{ .move_active_start = null, .move_connected_frame = null, .move_active_end = null },
                .{ .move_active_start = 1, .move_connected_frame = null, .move_active_end = null },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/--- (--- - ---)");
            try ctx.expectItemExists("cell_2/--- (1 - ---)");

            details.processFrame(&settings, &.{ .players = .{
                .{ .move_active_start = 1, .move_connected_frame = 2, .move_active_end = null },
                .{ .move_active_start = 1, .move_connected_frame = 2, .move_active_end = 3 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/2 (1 - ---)");
            try ctx.expectItemExists("cell_2/2 (1 - 3)");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw active frames correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Active Frames");

            details.processFrame(&settings, &.{ .players = .{
                .{ .move_active_start = null, .move_connected_frame = null, .move_active_end = null },
                .{ .move_active_start = 1, .move_connected_frame = null, .move_active_end = null },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/--- (---)");
            try ctx.expectItemExists("cell_2/--- (---)");

            details.processFrame(&settings, &.{ .players = .{
                .{ .move_active_start = 1, .move_connected_frame = 2, .move_active_end = null },
                .{ .move_active_start = 1, .move_connected_frame = 2, .move_active_end = 3 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/2 (---)");
            try ctx.expectItemExists("cell_2/2 (3)");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw recovery frames correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Recovery Frames");

            details.processFrame(&settings, &.{ .players = .{
                .{
                    .animation_total_frames = 5,
                    .animation_to_move_delta = 0,
                    .move_active_start = null,
                    .move_connected_frame = null,
                    .move_active_end = null,
                },
                .{
                    .animation_total_frames = 5,
                    .animation_to_move_delta = 0,
                    .move_active_start = 1,
                    .move_connected_frame = null,
                    .move_active_end = null,
                },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/--- (--- - ---)");
            try ctx.expectItemExists("cell_2/--- (--- - 4)");

            details.processFrame(&settings, &.{ .players = .{
                .{
                    .animation_total_frames = 5,
                    .animation_to_move_delta = 0,
                    .move_active_start = 1,
                    .move_connected_frame = 2,
                    .move_active_end = null,
                },
                .{
                    .animation_total_frames = 5,
                    .animation_to_move_delta = 0,
                    .move_active_start = 1,
                    .move_connected_frame = 2,
                    .move_active_end = 3,
                },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/3 (--- - 4)");
            try ctx.expectItemExists("cell_2/3 (2 - 4)");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw total frames correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Total Frames");

            details.processFrame(&settings, &.{ .players = .{
                .{
                    .animation_total_frames = null,
                    .animation_to_move_delta = 123,
                },
                .{
                    .animation_total_frames = 123,
                    .animation_to_move_delta = null,
                },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{
                    .animation_total_frames = 123,
                    .animation_to_move_delta = 0,
                },
                .{
                    .animation_total_frames = 123,
                    .animation_to_move_delta = 23,
                },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/100");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw frame advantage correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Frame Advantage");

            details.processFrame(&settings, &.{ .players = .{
                .{
                    .move_phase = .recovery,
                    .attack_type = .mid,
                    .move_active_start = 1,
                    .move_connected_frame = 2,
                    .move_active_end = 3,
                    .animation_frame = 5,
                    .animation_to_move_delta = 1,
                    .animation_total_frames = 6,
                },
                .{
                    .move_phase = .recovery,
                    .attack_type = .not_attack,
                    .move_active_start = null,
                    .move_connected_frame = null,
                    .move_active_end = null,
                    .animation_frame = 3,
                    .animation_to_move_delta = 1,
                    .animation_total_frames = 6,
                },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/+2 (+1, +3)");
            try ctx.expectItemExists("cell_2/-2 (-3, -1)");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw attack type correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Attack Type");

            details.processFrame(&settings, &.{ .players = .{
                .{ .attack_type = null },
                .{ .attack_type = .not_attack },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{ .attack_type = .high },
                .{ .attack_type = .mid },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/High");
            try ctx.expectItemExists("cell_2/Mid");

            details.processFrame(&settings, &.{ .players = .{
                .{ .attack_type = .low },
                .{ .attack_type = .special_low },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Low");
            try ctx.expectItemExists("cell_2/Special Low");

            details.processFrame(&settings, &.{ .players = .{
                .{ .attack_type = .unblockable_high },
                .{ .attack_type = .unblockable_mid },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Unblockable High");
            try ctx.expectItemExists("cell_2/Unblockable Mid");

            details.processFrame(&settings, &.{ .players = .{
                .{ .attack_type = .unblockable_low },
                .{ .attack_type = .throw },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Unblockable Low");
            try ctx.expectItemExists("cell_2/Throw");

            details.processFrame(&settings, &.{ .players = .{
                .{ .attack_type = .projectile },
                .{ .attack_type = .antiair_only },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Projectile");
            try ctx.expectItemExists("cell_2/Anti-Air Only");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw attack range correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Attack Range [m]");

            details.processFrame(&settings, &.{ .players = .{
                .{ .attack_range = null },
                .{ .attack_range = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/0.00");

            details.processFrame(&settings, &.{ .players = .{
                .{ .attack_range = 123.456 },
                .{ .attack_range = -456.789 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1.23");
            try ctx.expectItemExists("cell_2/-4.57");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw attack height correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Attack Height [cm]");

            details.processFrame(&settings, &.{
                .floor_z = 0,
                .players = .{
                    .{ .min_attack_z = null, .max_attack_z = null },
                    .{ .min_attack_z = 123.456, .max_attack_z = null },
                },
            }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/--- - ---");
            try ctx.expectItemExists("cell_2/123.46 - ---");

            details.processFrame(&settings, &.{
                .floor_z = 0,
                .players = .{
                    .{ .min_attack_z = null, .max_attack_z = 456.789 },
                    .{ .min_attack_z = 123.456, .max_attack_z = 456.789 },
                },
            }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/--- - 456.79");
            try ctx.expectItemExists("cell_2/123.46 - 456.79");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw recovery range correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Recovery Range [m]");

            details.processFrame(&settings, &.{ .players = .{
                .{ .recovery_range = null },
                .{ .recovery_range = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/0.00");

            details.processFrame(&settings, &.{ .players = .{
                .{ .recovery_range = 123.456 },
                .{ .recovery_range = -456.789 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1.23");
            try ctx.expectItemExists("cell_2/-4.57");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw hit outcome correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Hit Outcome");

            details.processFrame(&settings, &.{ .players = .{
                .{ .hit_outcome = null },
                .{ .hit_outcome = .none },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{ .hit_outcome = .blocked_standing },
                .{ .hit_outcome = .blocked_crouching },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Blocked Standing");
            try ctx.expectItemExists("cell_2/Blocked Crouching");

            details.processFrame(&settings, &.{ .players = .{
                .{ .hit_outcome = .juggle },
                .{ .hit_outcome = .screw },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Juggle");
            try ctx.expectItemExists("cell_2/Screw");

            details.processFrame(&settings, &.{ .players = .{
                .{ .hit_outcome = .grounded_face_down },
                .{ .hit_outcome = .grounded_face_up },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Grounded Face Down");
            try ctx.expectItemExists("cell_2/Grounded Face Up");

            details.processFrame(&settings, &.{ .players = .{
                .{ .hit_outcome = .counter_hit_standing },
                .{ .hit_outcome = .counter_hit_crouching },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Counter Hit Standing");
            try ctx.expectItemExists("cell_2/Counter Hit Crouching");

            details.processFrame(&settings, &.{ .players = .{
                .{ .hit_outcome = .normal_hit_standing },
                .{ .hit_outcome = .normal_hit_crouching },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Normal Hit Standing");
            try ctx.expectItemExists("cell_2/Normal Hit Crouching");

            details.processFrame(&settings, &.{ .players = .{
                .{ .hit_outcome = .normal_hit_standing_left },
                .{ .hit_outcome = .normal_hit_crouching_left },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Normal Hit Standing Left");
            try ctx.expectItemExists("cell_2/Normal Hit Crouching Left");

            details.processFrame(&settings, &.{ .players = .{
                .{ .hit_outcome = .normal_hit_standing_back },
                .{ .hit_outcome = .normal_hit_crouching_back },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Normal Hit Standing Back");
            try ctx.expectItemExists("cell_2/Normal Hit Crouching Back");

            details.processFrame(&settings, &.{ .players = .{
                .{ .hit_outcome = .normal_hit_standing_right },
                .{ .hit_outcome = .normal_hit_crouching_right },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Normal Hit Standing Right");
            try ctx.expectItemExists("cell_2/Normal Hit Crouching Right");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw combo hits correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Combo Hits");

            details.processFrame(&settings, &.{ .players = .{
                .{ .combo_hits = null },
                .{ .combo_hits = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/0");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .players = .{
                .{ .combo_hits = 123 },
                .{ .combo_hits = 456 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/456");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw combo damage correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Combo Damage");

            details.processFrame(&settings, &.{ .players = .{
                .{ .combo_damage = null },
                .{ .combo_damage = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/0");
            try ctx.expectItemExists("cell_2/0");

            details.processFrame(&settings, &.{ .players = .{
                .{ .combo_damage = 123 },
                .{ .combo_damage = 456 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/123");
            try ctx.expectItemExists("cell_2/456");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw posture correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Posture");

            details.processFrame(&settings, &.{ .players = .{
                .{ .posture = null },
                .{ .posture = .standing },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/Standing");

            details.processFrame(&settings, &.{ .players = .{
                .{ .posture = .crouching },
                .{ .posture = .downed_face_up },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Crouching");
            try ctx.expectItemExists("cell_2/Downed Face Up");

            details.processFrame(&settings, &.{ .players = .{
                .{ .posture = .downed_face_down },
                .{ .posture = .airborne },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Downed Face Down");
            try ctx.expectItemExists("cell_2/Airborne");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw blocking correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Blocking");

            details.processFrame(&settings, &.{ .players = .{
                .{ .blocking = null },
                .{ .blocking = .not_blocking },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/Not");

            details.processFrame(&settings, &.{ .players = .{
                .{ .blocking = .neutral_blocking_mids },
                .{ .blocking = .fully_blocking_mids },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Neutral Mids");
            try ctx.expectItemExists("cell_2/Fully Mids");

            details.processFrame(&settings, &.{ .players = .{
                .{ .blocking = .neutral_blocking_lows },
                .{ .blocking = .fully_blocking_lows },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Neutral Lows");
            try ctx.expectItemExists("cell_2/Fully Lows");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw crushing correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Crushing");

            details.processFrame(&settings, &.{ .players = .{
                .{ .crushing = null },
                .{ .crushing = .{} },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{ .crushing = .{ .high_crushing = true } },
                .{ .crushing = .{ .high_crushing = true, .low_crushing = true } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Highs");
            try ctx.expectItemExists("cell_2/Highs, Lows");

            details.processFrame(&settings, &.{ .players = .{
                .{ .crushing = .{ .unblockable_high_crushing = true } },
                .{ .crushing = .{ .high_crushing = true, .unblockable_high_crushing = true, .low_crushing = true } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/UB Highs");
            try ctx.expectItemExists("cell_2/Highs, UB Highs, Lows");

            details.processFrame(&settings, &.{ .players = .{
                .{ .crushing = .{ .anti_air_only_crushing = true } },
                .{ .crushing = .{ .high_crushing = true, .low_crushing = true, .invincibility = true } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Anti-Airs");
            try ctx.expectItemExists("cell_2/Everything");

            details.processFrame(&settings, &.{ .players = .{
                .{ .crushing = .{ .power_crushing = true } },
                .{ .crushing = .{ .high_crushing = true, .invincibility = true, .power_crushing = true } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Power-Crushing");
            try ctx.expectItemExists("cell_2/Everything, Power-Crushing");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw realignment mode correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Realignment Mode");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = null },
                .{ .realignment = .none },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/None");
            try ctx.expectItemExists("cell_2/None");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .homing },
                .{ .realignment = .standard_half_back },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Homing");
            try ctx.expectItemExists("cell_2/Standard Half Back");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .gradual_front_or_back_8_with_movement_far },
                .{ .realignment = .proportional_offset_1_5th },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Gradual Front Or Back 8 With Movement Far");
            try ctx.expectItemExists("cell_2/Proportional Offset 1\\/5th");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .capped_23_with_movement_tracks_side_movement },
                .{ .realignment = .face_world_origin },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Capped 23 With Movement Tracks Side Movement");
            try ctx.expectItemExists("cell_2/Face World Origin");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw realignment turns correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Realignment Turns");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = null },
                .{ .realignment = .finished },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Nothing");
            try ctx.expectItemExists("cell_2/Nothing");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .standard },
                .{ .realignment = .standard_with_movement },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Body");
            try ctx.expectItemExists("cell_2/Body And Movement");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .face_movement },
                .{ .realignment = .proportional_1_5th },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Body");
            try ctx.expectItemExists("cell_2/Body And Movement");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw realignment target correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Realignment Target");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = null },
                .{ .realignment = .none },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/None");
            try ctx.expectItemExists("cell_2/None");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .standard },
                .{ .realignment = .face_world_origin },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Opponent");
            try ctx.expectItemExists("cell_2/World Origin");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .face_movement },
                .{ .realignment = .face_world_origin },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Movement");
            try ctx.expectItemExists("cell_2/World Origin");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .proportional_offset_1_20th },
                .{ .realignment = .proportional_1_20th },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Opponent (+10° Offset)");
            try ctx.expectItemExists("cell_2/Opponent");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw realignment facing correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Realignment Facing");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = null },
                .{ .realignment = .none },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/None");
            try ctx.expectItemExists("cell_2/None");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .standard },
                .{ .realignment = .standard_back },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Front");
            try ctx.expectItemExists("cell_2/Back");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .arc_front_or_back_25 },
                .{ .realignment = .face_world_origin },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Front Or Back");
            try ctx.expectItemExists("cell_2/Front");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .one_sided_left, .animation_frame = 11, .animation_active_start = 20 },
                .{ .realignment = .one_sided_right, .animation_frame = 12, .animation_active_start = 20 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Front");
            try ctx.expectItemExists("cell_2/Front Or Back");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw realignment speed correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Realignment Speed");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = null },
                .{ .realignment = .none },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/None");
            try ctx.expectItemExists("cell_2/None");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .face_movement },
                .{ .realignment = .standard_half },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Instant");
            try ctx.expectItemExists("cell_2/Spread To Active (Max 1.5° For 7f, Then 7°, Airborne 0.5°)");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .homing },
                .{ .realignment = .proportional_offset_1_40th },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Spread To Active (Max 30°)");
            try ctx.expectItemExists("cell_2/Fraction (1\\/40)");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .proportional_by_distance },
                .{ .realignment = .gradual_front_or_back_10 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Fraction (By Distance)");
            try ctx.expectItemExists("cell_2/Gradual (Max 10°, Over 8f)");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .gradual_front_or_back_5 },
                .{ .realignment = .post_active },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Gradual (Max 5°, Over Airborne End Or Move)");
            try ctx.expectItemExists("cell_2/Spread Over Recovery");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .one_sided_left, .animation_frame = 11, .animation_active_start = 20 },
                .{ .realignment = .one_sided_right, .animation_frame = 12, .animation_active_start = 20 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Spread To Active (Max 2° For 7f, Then 3°, Airborne 1°)");
            try ctx.expectItemExists("cell_2/Gradual (Max 10°, Over 8f)");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw realignment reaction correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Realignment Reaction");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = null },
                .{ .realignment = .homing },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/None");
            try ctx.expectItemExists("cell_2/None");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .one_sided_left, .animation_frame = 11, .animation_active_start = 20 },
                .{ .realignment = .one_sided_right, .animation_frame = 12, .animation_active_start = 20 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Pause");
            try ctx.expectItemExists("cell_2/None");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .capped_3_tracks_side_movement },
                .{ .realignment = .slow },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Fixed Turn");
            try ctx.expectItemExists("cell_2/Pause");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .standard_back },
                .{ .realignment = .slow_plus },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Early Fixed Turn");
            try ctx.expectItemExists("cell_2/Pause");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw starting side movement correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Starting Side Movement");

            details.processFrame(&settings, &.{ .players = .{
                .{ .starting_side_movement_frames_left = null, .starting_side_movement_cooldown = 0 },
                .{ .starting_side_movement_frames_left = 0, .starting_side_movement_cooldown = null },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/No");

            details.processFrame(&settings, &.{ .players = .{
                .{ .starting_side_movement_frames_left = 9, .starting_side_movement_cooldown = 21 },
                .{ .starting_side_movement_frames_left = 1, .starting_side_movement_cooldown = null },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Yes (9f Left)");
            try ctx.expectItemExists("cell_2/Yes (1f Left)");

            details.processFrame(&settings, &.{ .players = .{
                .{ .starting_side_movement_frames_left = 0, .starting_side_movement_cooldown = 21 },
                .{ .starting_side_movement_frames_left = 0, .starting_side_movement_cooldown = 1 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/No (21f Cooldown)");
            try ctx.expectItemExists("cell_2/No (1f Cooldown)");

            details.processFrame(&settings, &.{ .players = .{
                .{ .starting_side_movement_frames_left = 0, .starting_side_movement_cooldown = 0 },
                .{ .starting_side_movement_frames_left = 0, .starting_side_movement_cooldown = 0 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/No");
            try ctx.expectItemExists("cell_2/No");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw realignment budget correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Realignment Budget [°]");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment_budget = null },
                .{ .realignment_budget = .{ .used = 0.25 * std.math.pi, .limit = std.math.pi } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/45.00 \\/ 180.00");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment_budget = .{ .used = -0.5 * std.math.pi, .limit = 2.0 * std.math.pi / 3.0 } },
                .{ .realignment_budget = .{ .used = 0, .limit = std.math.pi / 9.0 } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/-90.00 \\/ 120.00");
            try ctx.expectItemExists("cell_2/0.00 \\/ 20.00");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw fixed turn correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Fixed Turn [°\\/f]");

            details.processFrame(&settings, &.{ .players = .{
                .{ .fixed_turn = null },
                .{ .fixed_turn = .none },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/None");
            try ctx.expectItemExists("cell_2/None");

            details.processFrame(&settings, &.{ .players = .{
                .{ .fixed_turn = .{ .ongoing = .{ .speed = 0.25 * std.math.pi, .remaining_frames = 12 } } },
                .{ .fixed_turn = .{ .ongoing = .{ .speed = -std.math.pi / 180.0, .remaining_frames = 11.75 } } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/45.00 (12f Left)");
            try ctx.expectItemExists("cell_2/-1.00 (11.75f Left)");

            details.processFrame(&settings, &.{ .players = .{
                .{ .fixed_turn = .{ .ongoing = .{ .speed = 0, .remaining_frames = 1.0 / 3.0 } } },
                .{ .fixed_turn = .{ .ongoing = .{ .speed = 0, .remaining_frames = 2.999 } } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/0.00 (0.33f Left)");
            try ctx.expectItemExists("cell_2/0.00 (3f Left)");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw fixed turn effect correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Fixed Turn Effect");
            const ongoing = model.FixedTurn{ .ongoing = .{ .speed = 0.1, .remaining_frames = 10 } };

            details.processFrame(&settings, &.{ .players = .{
                .{ .fixed_turn = ongoing, .realignment = null },
                .{ .fixed_turn = .none },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/None");
            try ctx.expectItemExists("cell_2/None");

            details.processFrame(&settings, &.{ .players = .{
                .{ .fixed_turn = ongoing, .realignment = .post_active },
                .{ .fixed_turn = ongoing, .realignment = .standard },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Sole");
            try ctx.expectItemExists("cell_2/Combined");

            details.processFrame(&settings, &.{ .players = .{
                .{ .fixed_turn = ongoing, .realignment = .face_movement },
                .{ .fixed_turn = ongoing, .realignment = .slow },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Overridden");
            try ctx.expectItemExists("cell_2/Sole");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw realignment end correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Realignment End");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = null },
                .{ .realignment = .gradual_12 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Move End");
            try ctx.expectItemExists("cell_2/Move End");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .standard },
                .{ .realignment = .capped_4 },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/At Active");
            try ctx.expectItemExists("cell_2/3 Frames After Active");

            details.processFrame(&settings, &.{ .players = .{
                .{ .realignment = .one_sided_left },
                .{ .realignment = .one_sided_right },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Opponent Moves Right");
            try ctx.expectItemExists("cell_2/Opponent Moves Left");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw can interact correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Can Interact");

            details.processFrame(&settings, &.{ .players = .{
                .{ .can_interact = null },
                .{ .can_interact = false },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/No");

            details.processFrame(&settings, &.{ .players = .{
                .{ .can_interact = true },
                .{ .can_interact = false },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Yes");
            try ctx.expectItemExists("cell_2/No");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw throw escape phase correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Throw Escape Phase");

            details.processFrame(&settings, &.{ .players = .{
                .{ .throw_escape = null },
                .{ .throw_escape = .{ .phase = .in_escape_window } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/In Escape Window");

            details.processFrame(&settings, &.{ .players = .{
                .{ .throw_escape = .{ .phase = .escape_success } },
                .{ .throw_escape = .{ .phase = .escape_fail } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Escape Success");
            try ctx.expectItemExists("cell_2/Escape Fail");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw throw escape input mode correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Throw Escape Input Mode");

            details.processFrame(&settings, &.{ .players = .{
                .{ .throw_escape = null },
                .{ .throw_escape = null },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{ .throw_escape = .{ .phase = .in_escape_window, .input_mode = .press } },
                .{ .throw_escape = .{ .phase = .in_escape_window, .input_mode = .hold } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Press");
            try ctx.expectItemExists("cell_2/Hold");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw correct throw escape correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Correct Throw Escape");

            details.processFrame(&settings, &.{ .players = .{
                .{ .throw_escape = null },
                .{ .throw_escape = .{
                    .phase = .in_escape_window,
                    .correct_inputs = .{ .one = false, .two = false, .one_plus_two = false },
                } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{ .throw_escape = .{
                    .phase = .in_escape_window,
                    .correct_inputs = .{ .one = true, .two = false, .one_plus_two = false },
                } },
                .{ .throw_escape = .{
                    .phase = .in_escape_window,
                    .correct_inputs = .{ .one = false, .two = true, .one_plus_two = false },
                } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1");
            try ctx.expectItemExists("cell_2/2");

            details.processFrame(&settings, &.{ .players = .{
                .{ .throw_escape = .{
                    .phase = .in_escape_window,
                    .correct_inputs = .{ .one = false, .two = false, .one_plus_two = true },
                } },
                .{ .throw_escape = .{
                    .phase = .in_escape_window,
                    .correct_inputs = .{ .one = true, .two = true, .one_plus_two = false },
                } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1+2");
            try ctx.expectItemExists("cell_2/1 or 2");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw attempted throw escape correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Attempted Throw Escape");

            details.processFrame(&settings, &.{ .players = .{
                .{ .throw_escape = null },
                .{ .throw_escape = .{
                    .phase = .in_escape_window,
                    .attempted_input = .none,
                } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{ .throw_escape = .{
                    .phase = .in_escape_window,
                    .attempted_input = .one,
                } },
                .{ .throw_escape = .{
                    .phase = .in_escape_window,
                    .attempted_input = .two,
                } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1");
            try ctx.expectItemExists("cell_2/2");

            details.processFrame(&settings, &.{ .players = .{
                .{ .throw_escape = .{
                    .phase = .in_escape_window,
                    .attempted_input = .one_plus_two,
                } },
                .{ .throw_escape = .{
                    .phase = .in_escape_window,
                    .attempted_input = .one_plus_two,
                } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1+2");
            try ctx.expectItemExists("cell_2/1+2");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw throw escape attempt timing correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Throw Escape Attempt Timing");

            details.processFrame(&settings, &.{ .players = .{
                .{ .throw_escape = null },
                .{ .throw_escape = .{
                    .phase = .in_escape_window,
                    .attempted_input = .none,
                    .attempt_timing = .on_time,
                } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{ .throw_escape = .{
                    .phase = .in_escape_window,
                    .attempted_input = .one,
                    .attempt_timing = .on_time,
                } },
                .{ .throw_escape = .{
                    .phase = .in_escape_window,
                    .attempted_input = .two,
                    .attempt_timing = .late,
                } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/On Time");
            try ctx.expectItemExists("cell_2/Late");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw can move correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Can Move");

            details.processFrame(&settings, &.{ .players = .{
                .{ .can_move = null },
                .{ .can_move = false },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/No");

            details.processFrame(&settings, &.{ .players = .{
                .{ .can_move = true },
                .{ .can_move = false },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Yes");
            try ctx.expectItemExists("cell_2/No");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw input correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Input");

            details.processFrame(&settings, &.{ .players = .{
                .{ .input = null },
                .{ .input = .{} },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{ .input = .{ .up = true, .forward = true } },
                .{ .input = .{ .down = true, .back = true } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/uf");
            try ctx.expectItemExists("cell_2/db");

            details.processFrame(&settings, &.{ .players = .{
                .{ .input = .{ .up = true, .down = true } },
                .{ .input = .{ .forward = true, .back = true } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{ .input = .{ .button_1 = true } },
                .{ .input = .{ .button_2 = true, .button_3 = true } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1");
            try ctx.expectItemExists("cell_2/2+3");

            details.processFrame(&settings, &.{ .players = .{
                .{ .input = .{ .down = true, .forward = true, .button_4 = true } },
                .{ .input = .{
                    .up = true,
                    .back = true,
                    .button_1 = true,
                    .button_2 = true,
                    .button_3 = true,
                    .button_4 = true,
                } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/df4");
            try ctx.expectItemExists("cell_2/ub1+2+3+4");

            details.processFrame(&settings, &.{ .players = .{
                .{ .input = .{ .special_style = true } },
                .{ .input = .{ .special_style = true, .heat = true } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/SS");
            try ctx.expectItemExists("cell_2/SS+H");

            details.processFrame(&settings, &.{ .players = .{
                .{ .input = .{ .back = true, .rage = true } },
                .{ .input = .{
                    .down = true,
                    .back = true,
                    .button_1 = true,
                    .button_2 = true,
                    .button_3 = true,
                    .button_4 = true,
                    .special_style = true,
                    .rage = true,
                    .heat = true,
                } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/bR");
            try ctx.expectItemExists("cell_2/db1+2+3+4+SS+R+H");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw effective input correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Effective Input");

            details.processFrame(&settings, &.{ .players = .{
                .{ .effective_input = null },
                .{ .effective_input = .{} },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{ .effective_input = .{ .up = true, .forward = true } },
                .{ .effective_input = .{ .down = true, .back = true } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/uf");
            try ctx.expectItemExists("cell_2/db");

            details.processFrame(&settings, &.{ .players = .{
                .{ .effective_input = .{ .up = true, .down = true } },
                .{ .effective_input = .{ .forward = true, .back = true } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{ .effective_input = .{ .button_1 = true } },
                .{ .effective_input = .{ .button_2 = true, .button_3 = true } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1");
            try ctx.expectItemExists("cell_2/2+3");

            details.processFrame(&settings, &.{ .players = .{
                .{ .effective_input = .{ .down = true, .forward = true, .button_4 = true } },
                .{ .effective_input = .{
                    .up = true,
                    .back = true,
                    .button_1 = true,
                    .button_2 = true,
                    .button_3 = true,
                    .button_4 = true,
                } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/df4");
            try ctx.expectItemExists("cell_2/ub1+2+3+4");

            details.processFrame(&settings, &.{ .players = .{
                .{ .effective_input = .{ .special_style = true } },
                .{ .effective_input = .{ .special_style = true, .heat = true } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/SS");
            try ctx.expectItemExists("cell_2/SS+H");

            details.processFrame(&settings, &.{ .players = .{
                .{ .effective_input = .{ .back = true, .rage = true } },
                .{ .effective_input = .{
                    .down = true,
                    .back = true,
                    .button_1 = true,
                    .button_2 = true,
                    .button_3 = true,
                    .button_4 = true,
                    .special_style = true,
                    .rage = true,
                    .heat = true,
                } },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/bR");
            try ctx.expectItemExists("cell_2/db1+2+3+4+SS+R+H");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw in special style correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/In Special Style");

            details.processFrame(&settings, &.{ .players = .{
                .{ .in_special_style = null },
                .{ .in_special_style = false },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/No");

            details.processFrame(&settings, &.{ .players = .{
                .{ .in_special_style = true },
                .{ .in_special_style = false },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/Yes");
            try ctx.expectItemExists("cell_2/No");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw distance to opponent correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Distance To Opponent [m]");

            details.processFrame(&settings, &.{ .players = .{ .{}, .{} } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{
                    .root_position = .fromArray(.{ 0, 0, 0 }),
                    .hurt_cylinders = .initFill(.{ .cylinder = .{
                        .center = .fromArray(.{ 0, 0, 0 }),
                        .radius = 0,
                        .half_height = 0,
                    } }),
                },
                .{
                    .root_position = .fromArray(.{ 123.456, 0, 0 }),
                    .hurt_cylinders = .initFill(.{ .cylinder = .{
                        .center = .fromArray(.{ 123.456, 0, 0 }),
                        .radius = 0,
                        .half_height = 0,
                    } }),
                },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1.23");
            try ctx.expectItemExists("cell_2/1.23");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw centroid distance correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Centroid Distance [m]");

            details.processFrame(&settings, &.{ .players = .{ .{}, .{} } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{ .root_position = .fromArray(.{ 0, 0, 100 }) },
                .{ .root_position = .fromArray(.{ 123.456, 0, 0 }) },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1.23");
            try ctx.expectItemExists("cell_2/1.23");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw speed to opponent correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};
        const previous_frame = model.Frame{ .players = .{
            .{
                .root_position = .fromArray(.{ 0, 0, 0 }),
                .hurt_cylinders = .initFill(.{ .cylinder = .{
                    .center = .fromArray(.{ 0, 0, 0 }),
                    .radius = 0,
                    .half_height = 0,
                } }),
            },
            .{
                .root_position = .fromArray(.{ 150, 0, 0 }),
                .hurt_cylinders = .initFill(.{ .cylinder = .{
                    .center = .fromArray(.{ 150, 0, 0 }),
                    .radius = 0,
                    .half_height = 0,
                } }),
            },
        } };
        const frame = model.Frame{ .players = .{
            .{
                .root_position = .fromArray(.{ 0, 0, 0 }),
                .hurt_cylinders = .initFill(.{ .cylinder = .{
                    .center = .fromArray(.{ 0, 0, 0 }),
                    .radius = 0,
                    .half_height = 0,
                } }),
            },
            .{
                .root_position = .fromArray(.{ 123.456, 0, 0 }),
                .hurt_cylinders = .initFill(.{ .cylinder = .{
                    .center = .fromArray(.{ 123.456, 0, 0 }),
                    .radius = 0,
                    .half_height = 0,
                } }),
            },
        } };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Speed To Opponent [cm\\/f]");

            details.processFrame(&settings, &frame, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &frame, &previous_frame, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/26.54");
            try ctx.expectItemExists("cell_2/26.54");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw sideways speed correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};
        const previous_frame = model.Frame{ .players = .{
            .{ .root_position = .fromArray(.{ 0, 0, 0 }) },
            .{ .root_position = .fromArray(.{ 100, 9, 0 }) },
        } };
        const frame = model.Frame{ .players = .{
            .{ .root_position = .fromArray(.{ 0, 4, 0 }) },
            .{ .root_position = .fromArray(.{ 100, 4, 0 }) },
        } };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Sideways Speed [cm\\/f]");

            details.processFrame(&settings, &frame, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &frame, &previous_frame, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/4.00");
            try ctx.expectItemExists("cell_2/5.00");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw angle to body correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Angle To Body [°]");

            details.processFrame(&settings, &.{ .players = .{ .{}, .{} } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{
                    .root_position = .fromArray(.{ -1, 0, 0 }),
                    .body_rotation = 0,
                },
                .{
                    .root_position = .fromArray(.{ 1, 0, 0 }),
                    .body_rotation = 0.5 * std.math.pi,
                },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/-90.00");
            try ctx.expectItemExists("cell_2/0.00");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw body rotation correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};
        const previous_frame = model.Frame{ .players = .{
            .{ .body_rotation = 0.25 * std.math.pi },
            .{ .body_rotation = std.math.pi - 0.1 },
        } };
        const frame = model.Frame{ .players = .{
            .{ .body_rotation = 0.5 * std.math.pi },
            .{ .body_rotation = -std.math.pi + 0.1 },
        } };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Body Rotation Speed [°\\/f]");

            details.processFrame(&settings, &frame, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &frame, &previous_frame, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/45.00");
            try ctx.expectItemExists("cell_2/11.46");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw body rotation using the same players in the previous frame when sides switch" {
    const Test = struct {
        var settings = model.DetailsSettings{
            .column_1 = .left_player,
            .column_2 = .right_player,
            .rows_enabled = .{},
        };
        var details = Details{};
        const previous_frame = model.Frame{
            .players = .{ .{ .body_rotation = 0.2 }, .{ .body_rotation = 0 } },
            .left_player_id = .player_1,
        };
        const frame = model.Frame{
            .players = .{ .{ .body_rotation = 0.1 }, .{ .body_rotation = -0.2 } },
            .left_player_id = .player_2,
        };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Body Rotation Speed [°\\/f]");

            details.processFrame(&settings, &frame, &previous_frame, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/-11.46");
            try ctx.expectItemExists("cell_2/-5.73");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw angle to movement correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Angle To Movement [°]");

            details.processFrame(&settings, &.{ .players = .{ .{}, .{} } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(&settings, &.{ .players = .{
                .{
                    .root_position = .fromArray(.{ -1, 0, 0 }),
                    .body_rotation = 0.1,
                    .movement_rotation = 0,
                },
                .{
                    .root_position = .fromArray(.{ 1, 0, 0 }),
                    .body_rotation = 0.1,
                    .movement_rotation = 0.5 * std.math.pi,
                },
            } }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/-90.00");
            try ctx.expectItemExists("cell_2/0.00");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw movement rotation correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};
        const previous_frame = model.Frame{ .players = .{
            .{ .movement_rotation = 0.1 },
            .{ .movement_rotation = null },
        } };
        const frame = model.Frame{ .players = .{
            .{ .movement_rotation = 0 },
            .{ .movement_rotation = 0.5 },
        } };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Movement Rotation Speed [°\\/f]");

            details.processFrame(&settings, &frame, &previous_frame, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/-5.73");
            try ctx.expectItemExists("cell_2/---");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw distance to wall correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Distance To Wall [m]");

            details.processFrame(&settings, &.{
                .players = .{ .{}, .{} },
                .walls = .empty,
            }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(
                &settings,
                &.{
                    .players = .{
                        .{
                            .root_position = .fromArray(.{ -100, 0, 0 }),
                            .wall_colliders = .initFill(.{ .center = .fromArray(.{ -100, 0, 0 }), .radius = 10 }),
                        },
                        .{
                            .root_position = .fromArray(.{ 100, 0, 0 }),
                            .wall_colliders = .initFill(.{ .center = .fromArray(.{ 100, 0, 0 }), .radius = 20 }),
                        },
                    },
                    .walls = .{
                        .buffer = .{
                            model.Wall{ .edge_1 = .fromArray(.{ -233, -100 }), .edge_2_index = 1 },
                            model.Wall{ .edge_1 = .fromArray(.{ 576, -100 }), .edge_2_index = 2 },
                            model.Wall{ .edge_1 = .fromArray(.{ 576, 100 }), .edge_2_index = 3 },
                            model.Wall{ .edge_1 = .fromArray(.{ -233, 100 }), .edge_2_index = 0 },
                        } ++ @as([model.Walls.max_len - 4]model.Wall, @splat(undefined)),
                        .len = 4,
                    },
                },
                null,
                null,
            );
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1.23");
            try ctx.expectItemExists("cell_2/4.56");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw centroid distance to wall correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Centroid Distance To Wall [m]");

            details.processFrame(&settings, &.{
                .players = .{ .{}, .{} },
                .walls = .empty,
            }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(
                &settings,
                &.{
                    .players = .{
                        .{ .root_position = .fromArray(.{ -100, 0, 0 }) },
                        .{ .root_position = .fromArray(.{ 100, 0, 0 }) },
                    },
                    .walls = .{
                        .buffer = .{
                            model.Wall{ .edge_1 = .fromArray(.{ -223, -1 }), .edge_2_index = 1 },
                            model.Wall{ .edge_1 = .fromArray(.{ 556, -1 }), .edge_2_index = 2 },
                            model.Wall{ .edge_1 = .fromArray(.{ 556, 1 }), .edge_2_index = 3 },
                            model.Wall{ .edge_1 = .fromArray(.{ -223, 1 }), .edge_2_index = 0 },
                        } ++ @as([model.Walls.max_len - 4]model.Wall, @splat(undefined)),
                        .len = 4,
                    },
                },
                null,
                null,
            );
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/1.23");
            try ctx.expectItemExists("cell_2/4.56");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw angle to wall correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Angle To Wall [°]");

            details.processFrame(&settings, &.{
                .players = .{ .{}, .{} },
                .walls = .empty,
            }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/---");
            try ctx.expectItemExists("cell_2/---");

            details.processFrame(
                &settings,
                &.{
                    .players = .{
                        .{ .root_position = .fromArray(.{ -1, 0, 0 }) },
                        .{ .root_position = .fromArray(.{ 1, 0, 0 }) },
                    },
                    .walls = .{
                        .buffer = .{
                            model.Wall{ .edge_1 = .fromArray(.{ -100, -100 }), .edge_2_index = 1 },
                            model.Wall{ .edge_1 = .fromArray(.{ 300, -100 }), .edge_2_index = 2 },
                            model.Wall{ .edge_1 = .fromArray(.{ -100, 300 }), .edge_2_index = 0 },
                        } ++ @as([model.Walls.max_len - 3]model.Wall, @splat(undefined)),
                        .len = 4,
                    },
                },
                null,
                null,
            );
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/0.00");
            try ctx.expectItemExists("cell_2/-45.00");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw hit lines height correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Hit Lines Height [cm]");

            details.processFrame(&settings, &.{
                .floor_z = 0,
                .players = .{
                    .{ .hit_lines = .{
                        .buffer = undefined,
                        .len = 0,
                    } },
                    .{ .hit_lines = .{
                        .buffer = .{
                            .{ .line = .{
                                .point_1 = .fromArray(.{ 0, 0, 123.456 }),
                                .point_2 = .fromArray(.{ 0, 0, 456.789 }),
                            } },
                            undefined,
                            undefined,
                            undefined,
                            undefined,
                            undefined,
                            undefined,
                            undefined,
                        },
                        .len = 1,
                    } },
                },
            }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/--- - ---");
            try ctx.expectItemExists("cell_2/123.46 - 456.79");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw projectiles height correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Projectiles Height [cm]");

            details.processFrame(&settings, &.{
                .floor_z = 0,
                .players = .{
                    .{ .projectiles = .empty },
                    .{ .projectiles = .fromArray(.{model.Projectile{ .shape = .{ .sphere = .{
                        .center = .fromArray(.{ 0, 0, 290.123 }),
                        .radius = 100,
                    } } }}) },
                },
            }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/--- - ---");
            try ctx.expectItemExists("cell_2/190.12 - 390.12");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw hurt cylinders height correctly" {
    const Test = struct {
        var settings = model.DetailsSettings{ .rows_enabled = .{} };
        var details = Details{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 1280, .y = 720 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            details.draw(&settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window/table/Hurt Cylinders Height [cm]");

            details.processFrame(&settings, &.{
                .floor_z = 0,
                .players = .{
                    .{ .hurt_cylinders = null },
                    .{ .hurt_cylinders = .initFill(.{ .cylinder = .{
                        .center = .fromArray(.{ 0, 0, 100 }),
                        .radius = 0,
                        .half_height = 25,
                    } }) },
                },
            }, null, null);
            ctx.yield(1);
            try ctx.expectItemExists("cell_1/--- - ---");
            try ctx.expectItemExists("cell_2/75.00 - 125.00");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
