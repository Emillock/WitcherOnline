// Shared enemies (true co-op, milestone 1). The party leader's game owns the hostile NPCs near the party and
// broadcasts them ("en" channel); members mirror them as puppets (AI off, moved and healed from the leader's
// state) and send their hits to the leader ("hit" channel), who applies them to the real NPC. The leader's
// monsters attack members' ghosts; those hits go to the member ("hurt" channel) and land on their Geralt.
// Unmatched local hostiles near a member are hidden while they mirror the leader's world.

import function WO_FactsBaseline() : bool;
import function WO_FactsPage(pageSize : int) : string;

class r_CoopHostEnemy
{
    public var npc : CNewNPC;
    public var netId : int;
    public var lastSeenAt : float;
    public var deadAt : float;
    public var deadSends : int;   // snapshots that went out saying it is dead (a scene stops them: count, don't time)
    public var wound : name;      // the wound it came apart with (a cut-off head, a halved body)
    public var woundSends : int;
    public var attackSeq : int;
    public var attackAnim : name;
    public var attackTarget : string;  // the player it attacks, for members' copies to attack the same
    public var attackTask : string;    // which attack task (CoopAttackId), for copies to make the same attack
    public var attackTaskAt : float;   // when that task started (its animation's hit windows belong to it for 2.5 s)
    public var windowSeq : int;        // the attack whose first hit window was seen (tests: LogSync)
    public var pendingTask : string;   // an attack task that started but may yet be refused (see CommitAttack)
    public var pendingAt : float;
    public var pendingWall : int;
    public var pendingFrames : int;
    public var attackAnimAt : float;   // the animation's own time when it was named, and when that was (engine time)
    public var attackNamedAt : float;
    public var lastHitAt : float;      // when it was last hit, and whether that cut its current attack short
    public var taskRunning : bool;     // its attack task still runs (its hit windows belong to it, however late)
    public var phaseTime : float;      // a 3-state attack: the current phase's animation time last seen, its loop
    public var attackLoop : int;       // restarts, and the phase before (NextPhase)
    public var prevPhase : name;
    public var poseSnap : array<Vector>;  // its bones 0.12, 0.2, 0.3 s into an unnamed attack (PoseChecks)
    public var poseSnapTime : float;
    public var poseChecks : int;
    public var preAnim : name;         // the animation it played before its attack (OnEarlyAnimEvent), and when
    public var preAnimAt : float;
    public var earlyLogged : int;
    public var attackCut : bool;
    public var hitAnimTime : float;  // animation time of the current attack's hit
    public var hitSeq : int;         // hits it took, for members to replay the reaction
    public var wasInHitAnim : bool;  // ...and whether it was in a hit animation last frame (tests: LR)
    public var hitBy : string;
    public var hitReaction : int;
    public var moveSeq : int;        // its other animated moves (dodges, taunts, ...), for members to replay
    public var moveAnim : name;
    public var moveAnimTime : float;
    public var moveKind : string;    // "dodge", "taunt", "jumpback" (members' copies make the same move), or ""
    public var moveParam : int;      // its dodge direction or taunt type
    public var moveStartTime : float;  // the move animation's own time when it was named, and when that was
    public var moveNamedAt : float;
    public var projSeq : int;        // its last projectile, for members to fire a harmless copy
    public var projAt : float;
    public var projTemplate : string;
    public var projFrom : Vector;
    public var projTo : Vector;
    public var projAngle : float;
    public var projSpeed : float;
    public var projRange : float;
    public var fxWatch : array<name>;  // effects its attack tasks play from script (no animation event plays them on copies)
    public var fxActive : string;      // ...those playing now ("a,b"), sent with its attack
    public var directKey : string;     // the last effect its tasks put straight on a ghost ("user:type"), and when
    public var directAt : float;
    public var pendingGraph : string;  // a 3-state attack's graph event and attack type ("event:type", CoopGraphText)
    public var attackGraph : string;
    public var graphStarted : bool;    // ...its AttackEnd variable seen down, then up again (its end phase began)
    public var graphEnded : bool;
    public var graphEndType : int;     // the end phase's attack type (some pick it by the target's side or distance)
    public var graphPoses : int;       // tests: its poses logged so far (LP)
    public var stride : r_CoopStride;
}

// a monster of the leader's that died: what it left to loot, on its way to the members
class r_CoopDrop
{
    public var netId : int;
    public var npc : CActor;
    public var deadAt : float;
    public var spot : Vector;
}

// the same thing arriving in a member's game, waiting for its copy's body
class r_CoopDropHere
{
    public var leader : string;
    public var epoch : int;
    public var netId : int;
    public var heardAt : float;
    public var items : array<name>;
    public var counts : array<int>;
}

class r_CoopPuppet
{
    public var npc : CNewNPC;
    public var netId : int;
    public var seenAt : float;  // the last snapshot that named it (UpdatePuppets drops ones the leader went quiet on)
    public var heldSince : float;  // since when its clock has been stopped for the leader's scene (0: running)
    public var hitSoundAt : float;   // when to make sure a hit of this player's was heard (0: nothing waiting)
    public var hitSoundHeavy : bool; // which of the two the base game would have played
    public var killedAt : float;  // when it was killed here (it may yet be standing: see FreeStuckPuppet)
    public var stepFrom : Vector; // where it stood at the last tick, to measure how fast it moves (puppetStep)
    public var stepAt : float;
    public var stepDt : float;    // ...and how long that tick was, for how far it may be moved in the next
        default stepDt = 0.033;
    public var stepTarget : Vector;  // where its monster was then, to tell a copy catching up from one carried
    public var driveSpeed : float;   // the locomotion speed it was last given (DrivePuppetLocomotion)
    public var wound : name;        // the wound its monster came apart with in the leader's world
    public var woundAt : float;     // when that was heard of
    public var woundApplied : bool;
    public var spawned : bool;  // created here (destroyed on release) or a local twin (AI given back on release)
    public var aiId : int;
    public var target : Vector;
    public var yaw : float;
    public var hp : float;
    public var alive : bool;
    public var predictUntil : float;
    public var attackSeq : int;
    public var attackPlayedAt : float;
    public var attackActor : CActor;  // whom the leader's monster attacked (this player, or another player's character)
    public var attackFrom : float;    // its own attack may start from then (after a move under way) for 1.1 s
    public var attackTask : string;   // the leader's monster's attack task (CoopAttackId): this one first
    public var attackAnimText : string;  // and its animation, when known (diagnostics)
    public var attackTaskTaken : bool;   // its first attack task since (diagnostics)
    public var attackRunningSince : float;  // its attack task running since then (-1: none)
    public var puppetAnimText : string;  // its own first attack animation since (diagnostics)
    public var animsCompared : bool;
    public var aimedAt : float;       // when it was last told whom to attack (AimPuppet)
    public var slotAnimAt : float;  // an attack or move started playing (it stands meanwhile)
    public var slotAttackAt : float;  // the leader's attack animation started on its slot (SlotAttack)
    public var slotMoveAt : float;    // ...and its last move's (SlotMove)
    public var slotAnim : string;     // the animation last started on its slot, and when
    public var slotAnimStartAt : float;
    public var slotChecked : bool;    // whether that animation's hit window came (SlotAttackCheck)
    public var hitMirroredAt : float;
    public var attackCut : bool;      // the leader's monster's attack was cut short (StopSlotAttack)
    public var attackAnimAt : float;  // how far into the animation the leader's monster was when it was sent
    public var attackAnimGotAt : float;
    public var catchUpId : int;       // a faster animation speed while a late slot attack catches up (until catchUpUntil)
    public var catchUpUntil : float;
    public var slotRefusedAt : float;  // the slot refused the leader's animation (its own swing stands in)
    public var taskPending : string;  // its own attack task that started but may yet be refused (ConfirmPuppetTask)
    public var taskPendingAt : float;
    public var taskPendingFrames : int;
    public var moveSeq : int;
    public var projSeq : int;
    public var animAiId : int;
    public var hitSeq : int;
    public var wasInHitAnim : bool;
    public var wasDodging : bool;
    public var targetSpeed : float;   // how fast the leader's monster moves (m/s, smoothed), for its locomotion
    public var targetVel : Vector;    // ...and which way (m/s, smoothed), to aim where it will be (PuppetAim)
    public var velAgree : float;      // how steadily it keeps that direction (1 straight on, 0 turning): the lead
                                      // is only worth taking on a monster that is going somewhere
    public var lastTargetAt : float;
    public var stride : r_CoopStride;
    public var reactUntil : float;  // forced idle lifted until then, so the AI plays the hit reaction
    public var addedNoFinishers : array<name>;
    public var moveKind : string;   // a mirrored move its own AI is to make (see PlayMove), until moveUntil
    public var moveParam : int;
    public var movePlayedAt : float;
    public var moveUntil : float;
    public var moveStarted : bool;
    public var moveAnimSeen : name;  // its last move animation (OnPuppetMoveAnim)
    public var moveAnimSeenTime : float;
    public var moveAnimated : bool;  // the mirrored move's animation really started
    public var moveSignals : int;    // diagnostics of the current mirrored move (see TraceMove)
    public var moveAccepted : int;
    public var moveActivatedAt : float;
    public var moveActStatus : string;
    public var moveAnimAt : float;
    public var moveAnimName : name;
    public var moveRetargets : int;
    public var fxPlaying : array<name>;  // the leader's monster's script effects, played here too (ApplyFx)
    public var effectsShown : array<int>;  // ...and its status effects that show, listed (ApplyShownEffects)
    public var myHits : int;               // this player's hits on it sent to the leader
    public var hidden : bool;            // ...and hidden while it is (a wraith between its vanish and reappearance)
    public var graphAt : float;          // the leader's 3-state attack raised on its graph then (GraphAttack)
    public var graphEnded : bool;
    public var graphEndedAt : float;
    public var graphPoses : int;
    public var graphPending : string;   // ...to be raised then (after its slot swing blends out)
    public var graphDueAt : float;
}

// A copy that died, watched for a moment afterwards. The copy itself is dropped as soon as the leader stops
// naming its monster, which is sooner than a body takes to fall.
class r_CoopBody
{
    public var npc : CNewNPC;
    public var netId : int;
    public var killedAt : float;
    public var laidDown : bool;
}

// Feet swinging along the actor's facing over 1.5 s windows while it moves: a walking stride swings a foot tens of
// centimeters back and forth, a slide barely at all. Diagnostics for the locomotion of puppets.
class r_CoopStride
{
    public var bones : array<int>;
    public var lows : array<float>;
    public var highs : array<float>;
    public var boneLabel : string;
    public var pelvis : int;
    public var tries : int;
    public var windowStart : float;
    public var maxSwing : float;
    public var lastPos : Vector;
    public var lastAt : float;
    public var speed : float;

    default windowStart = -1;

    // the actor's own speed from its positions (m/s, smoothed); velocity reads 0 on monsters
    public function OwnSpeed(actor : CActor, now : float) : float
    {
        var pos : Vector;

        pos = actor.GetWorldPosition();
        if(lastAt > 0 && now - lastAt > 0.01)
        {
            speed = 0.8 * speed + 0.2 * VecDistance2D(pos, lastPos) / (now - lastAt);
        }
        lastPos = pos;
        lastAt = now;
        return speed;
    }

    public function Update(actor : CActor, moving : bool, now : float)
    {
        var base, facing : Vector;
        var offset : float;
        var i : int;

        if(!moving)
        {
            // a movement shorter than a window still counts
            if(windowStart >= 0 && now - windowStart >= 0.5)
            {
                CloseWindow();
            }
            windowStart = -1;
            return;
        }
        // searched while moving, once the actor is posed where it walks
        if(bones.Size() == 0 && tries < 30)
        {
            tries += 1;
            FindBones(actor);
        }
        if(bones.Size() == 0)
        {
            return;
        }
        if(windowStart >= 0 && now - windowStart > 1.5)
        {
            CloseWindow();
            windowStart = -1;
        }
        // against the pelvis of the same pose, so a slide moving the root between poses doesn't count
        base = actor.GetWorldPosition();
        if(pelvis >= 0)
        {
            base = MatrixGetTranslation(actor.GetBoneWorldMatrixByIndex(pelvis));
        }
        facing = VecFromHeading(actor.GetHeading());
        for(i = 0; i < bones.Size(); i += 1)
        {
            offset = VecDot(MatrixGetTranslation(actor.GetBoneWorldMatrixByIndex(bones[i])) - base, facing);
            if(windowStart < 0)
            {
                lows[i] = offset;
                highs[i] = offset;
            }
            else
            {
                lows[i] = MinF(lows[i], offset);
                highs[i] = MaxF(highs[i], offset);
            }
        }
        if(windowStart < 0)
        {
            windowStart = now;
        }
    }

    private function CloseWindow()
    {
        var i : int;

        for(i = 0; i < bones.Size(); i += 1)
        {
            maxSwing = MaxF(maxSwing, highs[i] - lows[i]);
        }
    }

    // the feet by their usual names, else the bones nearest points at foot height around the body (skeletons name
    // their feet differently; the root under the body doesn't count); the torso stands in for a missing pelvis
    private function FindBones(actor : CActor)
    {
        var offsets : array<Vector>;
        var pos, probe, found : Vector;
        var heading : float;
        var bone, i : int;

        pelvis = actor.GetBoneIndex('pelvis');
        if(pelvis < 0)
        {
            pelvis = actor.GetTorsoBoneIndex();
        }
        AddBone(actor.GetBoneIndex('l_foot'));
        AddBone(actor.GetBoneIndex('r_foot'));
        if(bones.Size() > 0)
        {
            boneLabel = "feet";
            return;
        }
        if(!actor.GetRootAnimatedComponent())
        {
            return;
        }
        pos = actor.GetWorldPosition();
        heading = actor.GetHeading();
        offsets.PushBack(VecFromHeading(heading) * 0.6 + VecFromHeading(heading - 90) * 0.3);
        offsets.PushBack(VecFromHeading(heading + 180) * 0.6 + VecFromHeading(heading - 90) * 0.3);
        offsets.PushBack(VecFromHeading(heading - 90) * 0.6);
        offsets.PushBack(VecFromHeading(heading + 90) * 0.6);
        for(i = 0; i < offsets.Size(); i += 1)
        {
            probe = pos + offsets[i];
            probe.Z += 0.1;
            bone = actor.GetRootAnimatedComponent().FindNearestBoneWS(probe);
            if(bone > 0)
            {
                found = MatrixGetTranslation(actor.GetBoneWorldMatrixByIndex(bone));
                if(VecDistance2D(found, pos) >= 0.05 && found.Z - pos.Z <= 0.5)
                {
                    AddBone(bone);
                }
            }
        }
        boneLabel = "";
        for(i = 0; i < bones.Size(); i += 1)
        {
            boneLabel += "#" + bones[i];
        }
    }

    private function AddBone(bone : int)
    {
        if(bone >= 0 && !bones.Contains(bone))
        {
            bones.PushBack(bone);
            lows.PushBack(0);
            highs.PushBack(0);
        }
    }
}

class r_CoopSuppressed
{
    public var npc : CNewNPC;
    public var aiId : int;
}

class r_CoopHit
{
    public var seq : int;
    public var netId : int;
    public var frac : float;
    public var effects : array<int>;  // what the hit applies (burning, knockdown, ...), applied by the leader
    public var lengths : array<float>;  // ...how long, for one put on without a hit (0: the game's own length)
    public var reaction : int;            // its hit reaction (EHitReactionType: a damage tick has none)
}

// a leader monster's hit on a member's ghost: raw damage before the ghost's own stats
class r_CoopHurt
{
    public var user : string;
    public var seq : int;
    public var netId : int;
    public var hitReaction : int;
    public var attackSeq : int;     // the attack that landed it, to line it up with the puppet's swing
    public var waiting : bool;      // member: its swing had not arrived yet, so it waits for it (RetimeHurt)
    public var hitAnimTime : float;
    public var due : float;         // member: when to apply it
    public var receivedAt : float;
    public var types : array<name>;
    public var values : array<float>;
    public var effects : array<int>; // EEffectType of the hit's buffs (bleeding, knockdown, ...)
    public var direct : bool;        // no hit: one effect its task put straight on the ghost, with its own duration and value
    public var duration : float;
    public var valueAdd : float;
    public var valueMul : float;
    public var victimFx : name;      // the effect its task played on the ghost as the hit landed
    public var queuedAt : float;     // leader: when it was captured (one swing striking a rider and its horse counts once)
    public var viaHorse : bool;      // leader: ...a hit on the member's horse
}

// a quest reward of the leader's that was paid here
class r_CoopReward
{
    public var seq : int;            // the leader's counter for it
    public var rewardName : name;
    public var mult : float;
    public var onItems : bool;       // the multiplier is on the items, not the crowns
    public var mark : int;           // rewardMark once it was paid
}

class r_CoopAck
{
    public var user : string;
    public var session : int;
    public var lastSeq : int;
    public var retiredSessions : array<int>;
}

class r_CoopEnemies
{
    private var epoch : int;    // this game as leader: changes on restart so members drop stale ids
    private var session : int;  // this game as member: lets the leader restart hit numbering
    private var nextNetId : int;
    private var nextHitSeq : int;

    private var hostEnemies : array<r_CoopHostEnemy>;
    private var acks : array<r_CoopAck>;
    private var hurts : array<r_CoopHurt>;
    private var nextHurtSeq : int;
    private var woundTick : int;       // changes every send: an unchanged payload goes out once
    // the round trip to the leader and back, measured on this game's own clock (pg out, pr back)
    private var pingBase : float;      // this game's clock when it first pinged (stamps are ms since then)
    private var nextPingAt : float;
    private var pingUsers : array<string>;   // leader: each member's last stamp, echoed back to all of them
    private var pingStamps : array<int>;
    private var pingEchoDue : bool;          // ...a stamp changed, so the echo is worth building
    private var rttUsers : array<string>;    // the round trip to each player whose party this game shares
    private var rttValues : array<float>;
    private var lastHurtSentCount : int;
    private var armedGhosts : array<CActor>;
    private var wasHost : bool;
    private var nextHostSendAt : float;   // when the next snapshot is due (advances by the interval, no drift)
    private var nextHurtSendAt : float;
    private var nextHitSendAt : float;
    // How often the leader describes its world to the members, and how often either side sends damage: 30 times a
    // second. At 10 the copies visibly trailed what the leader was fighting.
    private var sendInterval : float;
    // how often the leader's snapshots actually arrive here, measured (an older leader still sends 10 a second)
    public var snapPeriod : float;
    // counted over the last full second: this game's co-op loop passes (its frame rate) and, as the leader, the
    // snapshots it sent - the loop runs once a frame, so a slow game cannot reach the rate asked for
    public var ticksPerSec : int;
    public var sendsPerSec : int;
    private var rateWindowAt : float;
    private var ticksInWindow : int;
    private var sendsInWindow : int;
    private var hostSeq : int;

    private var puppets : array<r_CoopPuppet>;
    private var bodies : array<r_CoopBody>;   // ...and the bodies of ones that died (WatchBodies)
    private var suppressed : array<r_CoopSuppressed>;
    private var leaderName : string;
    private var leaderListsEffects : bool;  // its game lists its monsters' effects (a newer version: it sends its own with "hz")
    private var leaderEpoch : int;
    private var lastSnapshotSeq : int;
    private var lastSnapshotAt : float;
    private var pendingHits : array<r_CoopHit>;
    private var lastPuppetAction : W3DamageAction;  // this player's last damaging hit on a puppet, and its claim
    private var lastPuppetHit : r_CoopHit;
    private var lastHitSentCount : int;
    private var hurtAck : int;
    private var lastSentHurtAck : int;
    private var leaderListsMyHurts : bool;
    private var delayedHurts : array<r_CoopHurt>;

    // journal entries (quests, objectives) whose status changed this session, latest status per tag
    private var journalTags : array<name>;
    private var journalStatus : array<int>;
    private var journalTick : int;
    private var lastJournalSend : float;
    private var applyingJournal : bool;
    private var journalIndexTags : array<name>;
    private var journalIndexEntries : array<CJournalBase>;
    private var journalIndexBuiltAt : float;
    // tags that arrive changed: the game keeps a Latin-1 letter in a tag as one byte (0xF3 in a Polish tag), the client reads
    // text as UTF-8, and a name can only be made from what it read; keyed by the form a tag takes on the wire
    private var journalWireTags : array<name>;
    private var journalWireEntries : array<CJournalBase>;
    private var journalWireBuiltAt : float;

    // quest rewards this game handed its own player, newest last, and the counter that names them; sent with
    // the journal list, so a member earns what the leader's quests paid out
    private var rewardNames : array<name>;
    private var rewardSeqs : array<int>;
    private var rewardMults : array<float>;     // what haggling in the dialogue made the reward worth
    private var rewardItemMults : array<int>;   // 1: that multiplier is on the items, not the crowns
    private var rewardSeq : int;
    private var applyingReward : bool;
    private var gotRewards : array<name>;      // rewards this game gave itself, and when: not given twice
    private var gotRewardAt : array<float>;
    private var gotRewardMarks : array<int>;
    private var leaderGave : array<name>;      // ...and the ones its leader's quests paid for it, likewise
    private var leaderGaveAt : array<float>;
    private var leaderGaveMarks : array<int>;
    // Every reward moves the mark on and leaves it in the save as a fact, so after a load the saved mark says which
    // rewards the loaded game has had and which went with the game that was abandoned (SettleRewards).
    private var rewardMark : int;
    private var rewardsUnsettled : bool;           // a save was loaded and that has not been worked out yet
    private var leaderPaid : array<r_CoopReward>;  // the leader's rewards paid here since this member joined
    private var leaderOwed : array<r_CoopReward>;  // ...and the ones a reload took back, to be paid again
    private var factShareIds : array<string>;  // how much of a fact's sum here came from the leader, not from
    private var factShareVals : array<int>;    // this game's own play: what to discount when the two overlap
    private var factCorrectOff : bool;         // the tests' way to leave an overshot fact alone, to measure it
    private var leaderRewardSeen : int;        // the leader's highest reward counter dealt with here
    private var rewardBaseEpoch : int;         // the leader run those counters belong to

    // scenes and the leader's tracking (sent with the journal list)
    private var currentScene : string;
    private var sceneIsTest : bool;        // named by SetSceneForTest: the engine knows nothing of it
    private var sceneIdleSince : float;    // since when the engine has disagreed that a scene is playing
    private var sceneSkipSeq : int;

    // following the leader's scene: what it reported, which of the scene's inputs are left to try, and the
    // counters the tests read
    private var sceneSeq : int;                  // this game's own scene counter, sent with the path
    private var followPath : string;
    private var followKind : int;                // 1 a scene with gameplay, 2 a cutscene
    private var followSeq : int;
    private var followEpoch : int;               // the run of the leader's game those numbers belong to
    private var followDone : int;                // the leader scene counter already dealt with
    private var followInputs : array<string>;
    private var followTry : int;
    private var followNextAt : float;
    private var followSince : float;             // when the leader's scene was first heard of
    private var followEndedAt : float;           // when the leader left the scene this game followed
    private var followedScene : string;          // the scene this game started by following, while it plays
    public var followSkips : int;                // skips sent to leave a followed scene the leader has left
    public var sceneFollows : int;               // scenes this game started by following its leader
    public var sceneLines : int;                 // scene lines heard, before any of the checks below
    private var sceneLineAt : float;             // when this game last said what scene it is in
    private var sceneTick : int;                 // changes every send: an unchanged payload goes out once
    private var followForced : bool;             // the tests' way past the options menu (SetFollowForTest)
    public var sceneFollowTries : int;
    public var lastFollowInput : string;
    public var lastFollowFault : string;
    private var sceneSkipValue : int;
    private var applyingSkip : bool;
    private var sentTrackedQuest : name;
    // the journal snapshot the leader pages out
    private var snapTags : array<name>;
    private var snapPage : int;
    private var snapAt : float;
    private var snapTick : int;
    public var snapActive : int;        // how many of the snapshot's entries are active quests (the first pages)
    private var sentHighlighted : name;
    private var leaderTrackedQuest : name;
    private var leaderHighlighted : name;
    private var leaderSceneSeen : string;
    private var leaderSkipSeen : int;

    // quest facts: changes since this save was loaded, read from the engine by the client ASI
    private var factsReady : bool;
    private var nextFactsTry : float;
    private var lastFactsSend : float;
    private var factsTick : int;

    // this player's horse where it was left, as last sent (SendParkedHorse), and when; diagnostics: how many sent and
    // heard from others
    public var parkedText : string;
    private var parkedSentAt : float;
    public var parkedSent : int;
    public var parkedHeard : int;
    public var ownShownText : string;       // this player's effects that show, as last sent with the horse
    public var ghostEffectsShown : int;     // other players' effects put on their characters here
    public var ghostEffectsEnded : int;
    public var versionOverride : string;    // tests: send this as this game's version
    private var versionWarned : array<string>;  // players told about (by name: version)
    public var versionWarnings : int;
    public var muteHz : bool;               // tests: send no presence message (as an older W3Coop or server)
    public var muteMove : bool;             // tests: send no movement at all (a game paused on a menu or the map)
    public var muteHost : bool;             // tests: send no monster snapshot (a leader that went quiet)
    public var muteWoClock : bool;          // tests: leave Witcher Online's own clock sync out of it
    private var nearUsers : array<string>;  // players near, and since when (CheckSilentPlayers)
    private var nearSince : array<float>;
    private var silenceWarned : array<string>;
    public var silenceWarnings : int;
    private var lastSilenceCheck : float;
    private var partyAsked : string;       // the player the question on screen is about (OfferParty)
    private var askLeaveAt : float;        // when to ask about leaving the party (after no to trading; 0: not)
    private var travelLeader : string;     // the leader whose place was sampled last (CheckLeaderTravel)
    private var travelArea : int;
    private var travelPos : Vector;
    private var travelSampledAt : float;
    private var travelJumpAt : float;      // the leader's last jump not asked about yet (0: none)
    private var travelGoAt : float;        // accepted: travel then (0: not)
    public var travelOffers : int;         // tests
    public var travelGone : int;
    public var hostSendBytesMax : int;      // leader: its largest snapshot so far

    // this player's bombs and shots of the last 1.5 s (SendThrows), and the last of each other player's played here
    private var throwSeq : int;
    private var throwAts : array<float>;
    private var throwTexts : array<string>;
    private var throwUsers : array<string>;
    private var throwEpochs : array<int>;
    private var throwLastSeqs : array<int>;
    public var throwsSent : int;            // this player's bombs and shots sent
    public var lastThrow : string;
    public var throwCopies : int;           // other players' thrown or shot here from their character
    public var throwCopyFailures : int;
    public var throwDamageDropped : int;    // ...their hits here, dropped
    public var bombHitsSent : int;          // member: hits of its bombs on puppets, of hitsSent
    public var boltHitsSent : int;          // member: ...of its crossbow bolts

    // set while this game changes a puppet itself, so the damage hook lets it through
    public var applyingHostState : bool;

    // diagnostics for logs and the test bot
    public var hitsSent : int;
    public var hitsApplied : int;
    public var puppetsSpawned : int;
    public var puppetsKilled : int;  // puppets that died with the leader's monster
    public var puppetsTimedOut : int;  // puppets dropped because the leader stopped sending them
    public var leaderSilences : int;      // member: times its leader's game went quiet and its copies were held through it
    private var leaderSilentSince : float;
    public var puppetsFreed : int;     // puppets killed here that stayed standing and were let go
    public var puppetsLaidDown : int;  // dead copies that kept their feet and were put down (LayBodyDown)
    public var bodiesSettled : int;    // dead copies whose body was on the ground when it was looked at
    public var bodiesLeftStanding : int;  // ...and ones still on their feet, which no one should ever see
    public var puppetsSnapped : int;   // copies put where their monster is, too far behind to walk it off
    public var puppetStep : float;     // the fastest a copy was carried, m/s (diagnostics)
    public var puppetAnimStep : float; // ...and the fastest one of its monster's animations moved it
    public var charmedShared : int;    // leader: ticks a charmed monster was kept in the shared list
    public var charmedHurtsDropped : int;  // ...and hits of its own that were not sent on to the party
    public var woundsSeen : int;       // monsters that came apart here, for members' copies to come apart too
    public var woundsSent : int;
    public var woundsApplied : int;    // copies made to come apart the same way
    public var woundsUnknown : int;    // a wound this world's own monster does not define
    public var clocksFollowed : int;   // times this game's clock was set to the party leader's
    public var signGestures : int;     // sign casts played on another player's character here
    public var signHands : int;        // cast effects shown in another player's character's hand
    public var menuEntries : int;      // entries the player menu last built (see MenuAdd)
    public var twinsBound : int;
    public var spawnFailures : int;
    public var lastError : string;
    public var lastHitFrac : float;
    public var hurtsCaptured : int;
    public var ghostHitsSeen : int;
    public var hurtsApplied : int;
    public var hurtsDodged : int;
    public var hurtDamageTaken : float;
    public var attacksSeen : int;
    public var attacksPlayed : int;
    public var attackPlayFailures : int;
    public var puppetAttackEvents : int;  // member: attack animations that really played on puppets
    public var puppetOwnAttacks : int;    // member: attacks a puppet started by itself (should not happen)
    public var puppetWrongTargets : int;  // member: mirrored attacks a puppet aimed at someone else than the leader's monster
    public var puppetSameTasks : int;     // member: mirrored attacks a puppet made with the leader's monster's attack task
    public var puppetSwingSwaps : int;    // member: ... with another plain swing
    public var puppetOtherTasks : int;    // member: ... with another one (the same was not available in time)
    public var puppetSameAnims : int;     // member: puppets' attack animations the same as the leader's monster's
    public var lastAttackTask : string;   // leader
    public var lastPuppetTask : string;   // member: the last mirrored attack task a puppet took (expected->taken if another)
    public var puppetAttackQuickEnds : int;  // member: puppets' attack tasks over within 0.5 s (diagnostics)
    public var spellWrongTargets : int;   // member: puppets' spells spawned while aimed at another player
    public var attackAnimsCompared : int; // member: mirrored attacks whose two animations were compared (puppetSameAnims)
    public var lastAnimPair : string;
    public var gateAsked : int;           // member: diagnostics of PuppetAttackAllowed while an attack is due
    public var gateHeldByMove : int;
    public var gateOtherTask : int;
    public var lastGateDenied : string;  // expected/offered
    public var lastFxSpawn : string;      // diagnostics: the last FX entity a shared monster (leader) or puppet spawned
    public var puppetFxTasks : int;       // member: puppets' FX spawn tasks that started
    public var puppetAiFree : bool;       // puppets' AI free while their monster fights (tests can turn it off)
        default puppetAiFree = true;
    public var slotAttacks : bool;        // member: the leader's swing animations play on puppets' slots (tests can turn it off)
        default slotAttacks = true;
    public var attackSlot : name;         // the graph slot they play on
        default attackSlot = 'NPC_ANIM_SLOT';
    public var slotAttacksPlayed : int;   // member: attack animations started on a slot
    public var slotAttacksRefused : int;
    public var lastSlotState : string;    // diagnostics: the puppet's graph when its last slot attack started
    public var slotAttacksMissed : int;   // member: slot attacks whose hit window never came
    public var slotCatchUps : int;        // member: slot attacks and moves sped up to catch up
    public var slotMoves : bool;          // member: the leader's moves play on puppets' slots (tests can turn it off)
        default slotMoves = true;
    public var slotMovesPlayed : int;     // member: moves started on a slot
    public var slotDodgesParries : int;   // ...of them dodges and parries
    public var slotMovesRefused : int;
    public var leaderNamesAnims : bool;   // member: the leader names its monsters' attack animations (not 0.2.0)
    public var attackFalseStarts : int;   // leader: attack tasks refused right away (not sent)
    public var poseNaming : bool;         // leader: unnamed swings named from the monster's pose (tests can turn it off)
        default poseNaming = true;
    public var poseNamed : int;           // leader: swings named so
    private var poseTemplates : array<string>;  // leader: the swings each monster type made (parallel arrays, PoseLearn)
    private var poseAnims : array<name>;
    private var slotMissedOnce : array<string>;  // monsters (templates) whose last slot attack missed
    private var slotless : array<string>;        // ...and those that missed twice in a row: no slot attacks
    public var syncLog : array<string>;   // tests: "kind netId seq what engineTime wall=ms" events (LogSync), drained by the test bot
    public var spellSpawns : int;         // area spells (spawned roots, entities) by shared monsters (leader) or puppets (member)
    public var projectilesMuted : int;    // member: puppets' own projectiles that didn't fly (MutesShot)
    private var firingProjectileCopy : bool;
    public var projectileSpawner : CNewNPC;  // a monster whose task is spawning projectiles without a caster right now
    public var puppetDodgesSeen : int;    // member: puppets really dodging
    public var dodgesMirrored : int;      // member: the leader's monsters' dodges passed on to their puppets
    public var movesSeen : int;
    public var lastMoveAnim : name;
    public var lastMoveKind : string;
    public var lastMoveTask : string;     // leader: the task class that made it
    public var lastPuppetMoveAnim : name; // member
    public var moveAnimEvents : int;      // member: animation events of any NPC's move tasks (diagnostics)
    public var tauntsMirrored : int;      // member: of movesPlayed
    public var puppetTauntsStarted : int; // member: of puppetMovesStarted
    public var parriesMirrored : int;     // member: of movesPlayed
    public var puppetParriesStarted : int;  // member: of puppetMovesStarted
    public var movesAnimOnly : int;       // member: other moves (or from an older leader), as slot animations
    public var moveTrace : string;        // member: how the last mirrored moves went (diagnostics)
    public var movesPlayed : int;
    public var movePlayFailures : int;
    public var puppetMovesStarted : int;  // member: mirrored moves a puppet's own AI started
    public var puppetMovesAnimated : int; // member: of those, ones whose animation was seen playing
    public var puppetDodgesAnimated : int;
    public var puppetMovesMissed : int;   // member: mirrored moves it didn't start in time
    public var puppetOwnMoves : int;      // member: dodges, taunts, jump-backs a puppet started by itself (should not happen)
    public var projectilesSeen : int;
    public var hitEffectsSent : int;     // member: effects its hits carried
    public var ownEffectsSent : int;     // member: effects it put straight on puppets (Axii, Yrden), sent alone
    public var hurtsDroppedDead : int;   // leader: hurts not sent, their member dead; member: hurts dropped while dead
    public var linkRtt : float;          // member: the round trip to its leader (s, smoothed; 0 until measured)
    public var pingsHeard : int;         // member: echoes of its own pings that came back
    public var hurtsNoSwing : int;       // member: hits that arrived before the swing they belong to
    public var hurtsRetimed : int;       // ...of those, the ones whose swing came in time to land them on it
    public var hurtsExpired : int;       // leader: hurts too old to mean anything by the time they could be sent
    public var hitSoundsPlayed : int;    // member: hit sounds the copies would not have made themselves
    public var fightStates : int;        // leader: times its game was put into combat for a member's fight
    public var scenesHeard : int;        // party members heard entering a cutscene
    public var waitsOffered : int;       // ...and the offers to wait for them
    public var waitsTaken : int;
    private var waitingFor : string;     // whom this game is paused for (empty: nobody)
    private var waitingUntil : float;    // and when it gives up on them whatever happens
    private var waitAsked : string;      // whom it has already been asked about, for this scene of theirs
    public var sceneHurtsDropped : int;  // leader: hits on a member who was watching one
    public var sceneTargetsTurned : int; // leader: times such a member's character was left alone
    public var peopleHeard : int;        // member: lists of people the leader sent
    public var peopleListed : int;       // ...people in the last one
    public var peopleMissing : int;      // ...of them this world does not have
    public var peopleMissingNames : string;
    private var heardPeople : array<string>;  // the leader's last list, compared in this game's own tick
    private var heardSpots : array<Vector>;
    private var peopleDue : bool;
    private var peopleHeardAt : float;        // when the last list came; the figures go when they stop
    private var drops : array<r_CoopDrop>;      // the leader: deaths whose loot is not out yet
    private var dropsHere : array<r_CoopDropHere>;  // a member: loot lists waiting for their copy's body
    private var fallen : array<r_CoopBody>;         // a member: copies that died, for the loot that is still to come
    public var dropsSent : int;
    public var dropItemsSent : int;
    public var dropsHeard : int;
    public var dropsGiven : int;                // bodies here filled with what the leader's monster dropped
    public var dropItemsGiven : int;
    public var lastDrop : string;
    public var lastDropNames : string;          // what that drop was, as "|item|item|"

    public var questsBehind : int;            // quests the leader is further back on than this game
    public var lastQuestBehind : string;
    private var behindTold : array<name>;     // ...the ones already said out loud
    public var peopleMirrored : int;          // people of the leader's stood here because this world lacks them
    private var mirrorNames : array<string>;  // ...which ones, and the figures standing for them
    private var mirrors : array<CEntity>;
    public var peopleShared : int;        // leader: people in the last list it sent
    private var peopleTick : int;
    private var lastPeopleSend : float;
    private var peopleToldAt : float;    // member: when the last notice was shown, and about whom
    private var peopleToldNames : string;
    private var fightForced : bool;      // whether it is in one now
    private var fightingUntil : float;   // held a few seconds past the last sighting, so it cannot flicker
    // member: a moment after coming back to life in which the leader's world cannot hurt it (its copies and its
    // ghost there are only just back; damage from before would land on a player who has no idea what hit it)
    private var hurtGraceUntil : float;
    private var wasAlive : bool;
    public var killsCredited : int;      // member: puppets that died as this player's kill (it had hit them)
    public var effectTypesHeld : array<int>;  // leader: kinds of members' effects that took hold on its monsters
    public var localEffectsDropped : int;      // member: this world's own effects on puppets the leader's monsters didn't have
    public var heavyClaims : int;              // leader: members' hits applied as heavy ones
    public var horseHitsSeen : int;            // leader: shared monsters' hits on a riding member's horse (sent as hurts)
    public var hurtsMerged : int;              // leader: the same swing's second hit on a member (its horse and itself)
    public var horseHurtsApplied : int;        // member: hits on its horse while it rode (the horse took them)
    private var ownEffectKeys : array<string>;
    private var ownEffectAts : array<float>;
    public var processingDamage : int;   // inside a damage action (its effects go with its hit)
    public var hitEffectsApplied : int;  // leader: effects of members' hits applied to its monsters
    public var hitEffectsHeld : int;     // leader: of those, ones the monster had right after
    public var signVisualsPlayed : int;  // other players' sign visuals shown at their copies (remotePlayer.ws)
    public var signVisualsActive : int;
    public var signVisualsByType : array<int>;  // by ESignType
    public var quenShieldsShown : int;
    public var quenHitsShown : int;      // shields that went down with the sign's burst
    public var yrdenRunesShown : int;
    public var lastSignVisual : string;  // the last one's type, effects and whether the first went active
    public var assumeOldSigns : bool;    // tests: read others' snapshots as from a version without fields 73-79
    public var meleeHitsSent : int;
    public var signHitsSent : int;
    public var projectilesFired : int;
    public var projectileFailures : int;
    public var lastHurtDelay : float;
    public var hitReactionsMirrored : int;
    public var hitAnimsSeen : int;  // puppets entering a hit animation (shows the reactions really play)
    public var hostMaxSwing : float;    // stride of the leader's real monsters while they move (calibration)
    public var puppetMaxSwing : float;  // stride of puppets while their leader's monster moves
    public var strideBone : string;
    public var puppetLocomotion : bool;  // off: puppets only slide (the glide baseline for the stride tests)
    public var puppetLead : bool;        // off: copies chase the position they were told, with no lead (tests)
    public var hurtWait : float;         // how long a hit waits for the swing it belongs to (0: land it at once)
    public var pingLead : float;         // at most this much of the measured trip is led by (0: lead on staleness only)
    public var leadMetres : float;       // ...and at most this far ahead of the position it was told, whatever the speed
    public var hurtEffectsApplied : int;
    public var directEffectsSent : int;     // leader: effects its monsters' tasks put straight on members' ghosts
    public var directEffectsApplied : int;  // member: ...applied to this player
    public var directEffectsHeld : int;     // member: ...of them taking hold
    public var puppetEffectsDropped : int;  // member: puppets' own effects on others (DropsPuppetEffect)
    private var applyingHurt : bool;
    public var victimFxSent : int;          // leader: hit effects its monsters' tasks played on members' ghosts
    public var victimFxPlayed : int;        // member: ...played on this player
    public var fxChanges : int;             // leader: changes of its monsters' script effects (fxActive)
    public var fxMirrored : int;            // member: of those, effects started on puppets
    public var lastFx : string;
    public var effectsListed : int;         // leader: status effects of its monsters that show (ShownEffects)
    public var effectsMirrored : int;       // member: ...listed for puppets
    public var effectsMirrorHeld : int;     // member: ...of them on the puppet then
    public var effectsMirrorEnded : int;    // member: ...taken off again when they ended on the leader's monster
    public var graphAttacksSeen : int;      // leader: 3-state attacks sent with their graph event
    public var graphAttacksPlayed : int;    // member: ...raised on puppets' graphs
    public var graphAttacksRefused : int;
    public var graphEndsPlayed : int;
    public var journalApplied : int;
    public var snapsApplied : int;      // entries taken from a snapshot page rather than the change list
    private var journalMirrorOff : bool;   // tests: the leader's journal is heard, not applied (SetJournalMirrorForTest)
    private var heardTags : array<name>;   // ...and what it said, entry by entry
    private var heardStatus : array<int>;
    public var snapPages : int;         // snapshot pages heard
    public var lastSnapApplied : name;
    public var lastSnapStatus : int;
    public var lastJournalApplied : name;
    public var journalMessages : int;   // journal lists accepted from the leader
    public var journalMissing : int;    // entries this game could not find
    public var journalWireFound : int;  // ...found only by the form their tag takes on the wire
    public var lastJournalSeen : string;
    public var trackedApplied : int;
    public var lastTrackedApplied : name;
    public var skipsApplied : int;
    public var factsApplied : int;
    public var lastFactApplied : string;
    public var lastJournalAppliedStatus : int;
    public var rewardsShared : int;     // leader: quest rewards put on the wire
    public var rewardsApplied : int;    // member: ...given here as well
    public var rewardsOwn : int;        // member: ...skipped, this game had just paid them itself
    public var rewardsHaggled : int;    // member: ...paid at what the leader's dialogue haggled them to
    public var rewardsRefused : int;    // member: this game's OWN copy of a reward its leader had just paid it
    public var rewardsRepaid : int;     // member: leader's rewards paid again after a reload took them back
    public var factsCorrected : int;    // member: facts both games raised, put back to one game's worth
    public var lastRewardApplied : name;

    default puppetLocomotion = true;
    default puppetLead = true;
    default hurtWait = 0.2;
    default pingLead = 0.15;
    default leadMetres = 2.5;
    default sendInterval = 0.0333;
    default snapPeriod = 0.1;
    default lastSnapshotAt = -999;
    default lastJournalSend = -999;
    default lastFactsSend = -999;
    default journalIndexBuiltAt = -999;

    private function EnsureIds()
    {
        if(epoch == 0)
        {
            epoch = RandRange(1000000000, 1);
            session = RandRange(1000000000, 1);
            nextNetId = 1;
            nextHitSeq = 1;
            nextHurtSeq = 1;
        }
    }

    // 0 off, 1 leader of a party with members, 2 member
    public function GetRole() : int
    {
        var client : r_MultiplayerClient;
        var globals : array<r_RemotePlayer>;
        var localOnly : bool;
        var me : string;
        var i : int;

        client = theGame.r_getMultiplayerClient();
        localOnly = theGame.GetInGameConfigWrapper().GetVarValue('MPGhosts_Main', 'MPGhosts_LocalEnemiesOnly');
        if(!client || localOnly)
        {
            return 0;
        }

        if(client.getInParty() && client.getJoinedParty() != "" && client.getJoinedParty() != "none")
        {
            return 2;
        }

        me = client.getUsername();
        globals = client.getGlobalPlayers();
        for(i = 0; i < globals.Size(); i += 1)
        {
            if(globals[i] && globals[i].inParty && globals[i].joinedParty == me)
            {
                return 1;
            }
        }
        return 0;
    }

    // called every frame from the client's tick while in game
    public function Tick()
    {
        var client : r_MultiplayerClient;
        var role : int;
        var now : float;
        var fxChanged : bool;

        client = theGame.r_getMultiplayerClient();
        if(!client || !thePlayer)
        {
            return;
        }

        EnsureIds();
        now = WO_Now();
        if(thePlayer.IsAlive() != wasAlive)
        {
            wasAlive = thePlayer.IsAlive();
            if(wasAlive)
            {
                hurtGraceUntil = now + 1.5;
            }
        }
        ticksInWindow += 1;
        if(now - rateWindowAt >= 1.0)
        {
            ticksPerSec = ticksInWindow;
            sendsPerSec = sendsInWindow;
            ticksInWindow = 0;
            sendsInWindow = 0;
            rateWindowAt = now;
        }
        HealSceneFlag(now);
        HoldForScene(now);
        RetryFactsBaseline(now);
        SendParkedHorse(now);
        CheckSilentPlayers(now);
        AskLeaveParty(now);
        ClearThrows(now);
        role = GetRole();
        CheckLeaderTravel(now, role);

        if(role == 1)
        {
            if(poseNaming)
            {
                PoseChecks(now);
            }
            fxChanged = PollFx();
            if(PollGraphs(now))
            {
                fxChanged = true;
            }
            if(CommitDueAttacks(now) || fxChanged || DueNow(now, nextHostSendAt, HostInterval()))
            {
                HostCollect(client, now);
                HostSend();
            }
            MeasureHostStrides(now);
            SendHurts(now);
            if(TrackingChanged())
            {
                lastJournalSend = -999;
            }
            if(currentScene != "" && now - sceneLineAt > 1.0)
            {
                SendSceneLine();   // again: a member listening only now can still follow this cutscene
            }
            SendJournal(now);
            SendJournalSnapshot(now);
            SendFacts(now);
            SendNearPeople(now);
            SendDrops(now);
            SendWounds();
            SendPing(now);
            SendPingEcho();
            LeaderFightState(now);
            NoticeGhostDue(now);
            wasHost = true;
        }
        else if(wasHost)
        {
            DropFightState();
            hostEnemies.Clear();
            hurts.Clear();
            DisarmGhosts();
            HostSend();
            SendHurts(now);
            wasHost = false;
        }

        if(role == 2)
        {
            if(leaderName != client.getJoinedParty())
            {
                ReleaseAll();
                pendingHits.Clear();
                leaderName = client.getJoinedParty();
                leaderListsEffects = false;
                leaderEpoch = 0;
                rewardBaseEpoch = 0;   // a party left and rejoined: what it paid in between is not ours either
                factShareIds.Clear();  // and what a past leader's facts put here now counts as this game's own
                factShareVals.Clear();
                leaderTrackedQuest = '';   // the leader's focus applies again, whatever was tracked meanwhile
                leaderHighlighted = '';
                fallen.Clear();   // its monsters are numbered from 1 too
                lastSnapshotSeq = 0;
                hurtAck = 0;
                delayedHurts.Clear();
            }

            // the leader's snapshots also stop while its game sits in a menu; far from the leader, this world
            // runs its own monsters again. A leader in a scene or whose game has stopped is held as its copies are,
            // to the same 30 s: this let them all go at 8 s, past which the copies' own hold never got to count.
            if(!LeaderNear() || now - lastSnapshotAt > 30.0 || (now - lastSnapshotAt > 8.0 && !LeaderHeld(now)))
            {
                ReleaseAll();
            }
            else
            {
                ArmLeaderGhost();
                UpdatePuppets(now);
            }
            WatchBodies(now);
            ApplyDueHurts(now);
            SendHits(now);
            SendPing(now);
            SendPingEcho();
            GiveDrops(now);
            CheckMissingPeople();
            FollowLeaderScene(now);
            OfferToWaitForLeader(now);
            if(mirrors.Size() > 0 && now - peopleHeardAt > 8.0)
            {
                SendEveryoneAway();   // the leader went quiet: nobody is left standing for it
            }
        }
        else
        {
            if(puppets.Size() > 0 || suppressed.Size() > 0 || mirrors.Size() > 0)
            {
                ReleaseAll();
            }
            leaderName = "";   // also with nothing to release: joining the same leader again starts over
        }
        if(role != 2 && !wasHost && armedGhosts.Size() > 0)
        {
            DisarmGhosts();
        }
    }

    // ---------------------------------------------------------------- leader

    private function HostCollect(client : r_MultiplayerClient, now : float)
    {
        var candidates : array<CActor>;
        var entities : array<CGameplayEntity>;
        var globals : array<r_RemotePlayer>;
        var attitudeRef : CGameplayEntity;
        var npc : CNewNPC;
        var e : r_CoopHostEnemy;
        var me : string;
        var area : int;
        var i, j : int;

        candidates = thePlayer.GetNPCsAndPlayersInRange(40, 48, '', FLAG_Attitude_Hostile + FLAG_OnlyAliveActors + FLAG_ExcludePlayer);

        me = client.getUsername();
        area = WO_CurrentAreaCode();
        globals = client.getGlobalPlayers();
        for(i = 0; i < globals.Size(); i += 1)
        {
            if(!globals[i] || !globals[i].inParty || globals[i].joinedParty != me || globals[i].area != area
                || VecDistance(globals[i].pos, thePlayer.GetWorldPosition()) > COOP_SHARE_RANGE())
            {
                continue;
            }

            // hostile to the member's ghost (armed below) as well as to this Geralt
            attitudeRef = GhostOf(globals[i].username);
            if(!attitudeRef)
            {
                attitudeRef = thePlayer;
            }
            entities.Clear();
            FindGameplayEntitiesInSphere(entities, globals[i].pos, 40, 48, '', FLAG_Attitude_Hostile + FLAG_OnlyAliveActors, attitudeRef);
            for(j = 0; j < entities.Size(); j += 1)
            {
                if((CActor)entities[j] && !candidates.Contains((CActor)entities[j]))
                {
                    candidates.PushBack((CActor)entities[j]);
                }
            }
        }

        for(i = 0; i < candidates.Size(); i += 1)
        {
            npc = (CNewNPC)candidates[i];
            if(!npc || npc.HasTag('MPEntity') || npc.IsHorse())
            {
                continue;
            }

            e = FindHostEnemyByNpc(npc);
            if(!e)
            {
                // (a member hides its own monsters the leader doesn't share; 24 drowners took 2.7 KB a snapshot)
                if(hostEnemies.Size() >= 48)
                {
                    continue;
                }
                e = new r_CoopHostEnemy in this;
                e.npc = npc;
                e.netId = nextNetId;
                e.deadAt = -1;
                nextNetId += 1;
                hostEnemies.PushBack(e);
            }
            e.lastSeenAt = now;
        }

        ArmGhosts(client);

        // keep dead enemies for a few seconds so members see the death; drop ones out of range
        for(i = hostEnemies.Size() - 1; i >= 0; i -= 1)
        {
            e = hostEnemies[i];
            if(!e.npc)
            {
                hostEnemies.Erase(i);
                continue;
            }
            if(e.deadAt < 0 && !e.npc.IsAlive())
            {
                e.deadAt = now;
                WatchDrop(e, now);
            }
            WatchWound(e, now);
            // Charmed by this Geralt (Axii's puppet): it is hostile to nobody now, and the search that finds
            // monsters to share looks for hostility, so it would fall out of this list and its copies would time
            // out - in a member's world its own monster would get its AI back and come for the member again. It is
            // the same monster the members are watching, so it stays here while the charm lasts.
            if(e.deadAt < 0 && e.npc.HasBuff(EET_AxiiGuardMe) && NearAnyMember(e.npc.GetWorldPosition(), 60))
            {
                e.lastSeenAt = now;
                charmedShared += 1;
            }
            // 60 snapshots of "it is dead" (about 2 s of a normal fight) instead of 4 s of clock: no tick runs
            // while this game is in a scene, and a death retired meanwhile was never told to anyone. The 30 s is
            // for the case where nothing is going out at all.
            if((e.deadAt >= 0 && (e.deadSends >= 60 || now - e.deadAt > 30.0))
                || (e.deadAt < 0 && now - e.lastSeenAt > 3.0))
            {
                hostEnemies.Erase(i);
            }
        }
    }

    // "en epoch seq area acks{user session lastSeq} templates{path}
    //  enemies{netId tpl appearance x y z yaw hp alive attackSeq attackAnim hitSeq hitBy hitReaction moveSeq move
    //  attackTarget projSeq [projTpl fromX fromY fromZ toX toY toZ angle speed range]}" (projSeq 0 = no projectile in the
    //  last 1.5 s; move: see MoveText)
    // 30 snapshots a second for a normal fight; with a crowd the gap grows so that roughly the same amount goes
    // on the wire either way (and the member's slide follows, since it measures what arrives)
    // One of the leader's monsters is fighting a party member's character nearby: that is the leader's fight too,
    // so its game is put into combat for it (and let out a few seconds after the last one stops).
    private function LeaderFightState(now : float)
    {
        var target : CActor;
        var e : r_CoopHostEnemy;
        var i : int;

        for(i = 0; i < hostEnemies.Size(); i += 1)
        {
            e = hostEnemies[i];
            if(e.npc)
            {
                if(e.deadAt < 0)
                {
                    target = e.npc.GetTarget();
                    if(target)
                    {
                        if(target.HasTag('MPEntity'))
                        {
                            if(VecDistance(e.npc.GetWorldPosition(), thePlayer.GetWorldPosition()) < 50)
                            {
                                fightingUntil = now + 5.0;
                            }
                        }
                    }
                }
            }
        }
        if(now < fightingUntil)
        {
            if(!fightForced)
            {
                fightForced = true;
                fightStates += 1;
                thePlayer.GetPlayerMode().ForceCombatMode(FCMR_Default);
            }
            return;
        }
        DropFightState();
    }

    private function DropFightState()
    {
        if(!fightForced)
        {
            return;
        }
        fightForced = false;
        fightingUntil = 0;
        thePlayer.GetPlayerMode().ReleaseForceCombatMode(FCMR_Default);
    }

    private function HostInterval() : float
    {
        if(hostEnemies.Size() <= 8)
        {
            return sendInterval;
        }
        return ClampF(sendInterval * ((float)hostEnemies.Size()) / 8.0, sendInterval, 0.1);
    }

    // True when `next` has come round, and books the one after it. A long stall (a loading screen) starts over
    // instead of firing a burst to catch up.
    private function DueNow(now : float, out next : float, interval : float) : bool
    {
        if(next <= 0)
        {
            next = now + interval;
            return true;
        }
        if(now < next)
        {
            return false;
        }
        if(now - next > interval * 8)
        {
            next = now + interval;
        }
        else
        {
            while(next <= now)
            {
                next += interval;
            }
        }
        return true;
    }

    private function HostSend()
    {
        var templates : array<string>;
        var body : string;
        var tpl : string;
        var pos : Vector;
        var e : r_CoopHostEnemy;
        var tplIndex : int;
        var alive : int;
        var i : int;
        var now : float;

        if(muteHost)
        {
            return;
        }
        now = WO_Now();
        sendsInWindow += 1;
        hostSeq += 1;
        body = "";
        for(i = 0; i < hostEnemies.Size(); i += 1)
        {
            e = hostEnemies[i];
            tpl = CoopEncode(e.npc.GetReadableName());
            tplIndex = templates.FindFirst(tpl);
            if(tplIndex < 0)
            {
                templates.PushBack(tpl);
                tplIndex = templates.Size() - 1;
            }

            pos = e.npc.GetWorldPosition();
            alive = 0;
            if(e.deadAt < 0)
            {
                alive = 1;
            }
            else
            {
                e.deadSends += 1;
            }

            body += " " + e.netId + " " + tplIndex + " " + CoopEncode(NameToString(e.npc.GetAppearance()))
                + " " + FloatToStringPrec(pos.X, 2) + " " + FloatToStringPrec(pos.Y, 2) + " " + FloatToStringPrec(pos.Z, 2)
                + " " + FloatToStringPrec(e.npc.GetHeading(), 1) + " " + FloatToStringPrec(MaxF(0, e.npc.GetHealthPercents()), 4)
                + " " + alive + " " + e.attackSeq + " " + CoopEncode(AttackText(e))
                + " " + e.hitSeq + " " + CoopEncode(e.hitBy) + " " + e.hitReaction
                + " " + e.moveSeq + " " + CoopEncode(MoveText(e)) + " " + CoopEncode(e.attackTarget);

            if(e.projSeq > 0 && now - e.projAt < 1.5)
            {
                tpl = CoopEncode(e.projTemplate);
                tplIndex = templates.FindFirst(tpl);
                if(tplIndex < 0)
                {
                    templates.PushBack(tpl);
                    tplIndex = templates.Size() - 1;
                }
                body += " " + e.projSeq + " " + tplIndex
                    + " " + FloatToStringPrec(e.projFrom.X, 2) + " " + FloatToStringPrec(e.projFrom.Y, 2) + " " + FloatToStringPrec(e.projFrom.Z, 2)
                    + " " + FloatToStringPrec(e.projTo.X, 2) + " " + FloatToStringPrec(e.projTo.Y, 2) + " " + FloatToStringPrec(e.projTo.Z, 2)
                    + " " + FloatToStringPrec(e.projAngle, 1) + " " + FloatToStringPrec(e.projSpeed, 1) + " " + FloatToStringPrec(e.projRange, 1);
            }
            else
            {
                body += " 0";
            }
        }

        body = "coop en " + epoch + " " + hostSeq + " " + WO_CurrentAreaCode() + " " + AcksText() + " " + TemplatesText(templates)
            + " " + hostEnemies.Size() + body;
        hostSendBytesMax = Max(hostSendBytesMax, StrLen(body));
        WO_Send(body);
    }

    // "task|anim|time|cut|fx" (CoopAttackId, "" without a task; the animation as soon as it is known, how far into it
    // the monster is now, "1" once a hit cut it short, and its script effects playing now, see PollFx; the tail is left
    // out while empty). 0.2.0 members take the text as an animation name, which they don't use, and attack.
    private function AttackText(e : r_CoopHostEnemy) : string
    {
        var cut, loop, fx : string;

        cut = "";
        if(e.attackCut)
        {
            cut = "|1";
        }
        fx = "";
        if(e.fxActive != "" || e.attackGraph != "")
        {
            fx = "|" + e.fxActive;
            if(!e.attackCut)
            {
                cut = "|0";
            }
        }
        // a 3-state attack: "|event:type:0", from its end phase on "|event:endType:1"
        if(e.attackGraph != "" && e.graphEnded)
        {
            fx += "|" + StrBeforeFirst(e.attackGraph, ":") + ":" + e.graphEndType + ":1";
        }
        else if(e.attackGraph != "")
        {
            fx += "|" + e.attackGraph + ":0";
        }
        if(!IsNameValid(e.attackAnim))
        {
            if(cut != "")
            {
                return e.attackTask + "||0" + cut + fx;
            }
            return e.attackTask + "|";
        }
        loop = "";
        if(e.attackLoop > 0)
        {
            loop = "#" + e.attackLoop;
        }
        return e.attackTask + "|" + NameToString(e.attackAnim) + loop + "|"
            + FloatToStringPrec(e.attackAnimAt + WO_Now() - e.attackNamedAt, 2) + cut + fx;
    }

    // Effects a shared monster's tasks play from script (a fugas' vomit through its loop, a bite's blood as it lands, a
    // wraith's vanishing): animation events play theirs on copies too, these only here. The ones playing now go with its
    // attack, and "!hidden" while it is invisible (a wraith between vanishing and reappearing); true when that changed
    // (sent at once).
    private function PollFx() : bool
    {
        var e : r_CoopHostEnemy;
        var text : string;
        var changed : bool;
        var i, j : int;

        for(i = 0; i < hostEnemies.Size(); i += 1)
        {
            e = hostEnemies[i];
            if(!e.npc)
            {
                continue;
            }
            // (tests: when it enters a hit animation, LR, to compare with its copies' MR)
            if(e.npc.IsInHitAnim() && !e.wasInHitAnim)
            {
                LogSync("LR", e.netId, e.hitSeq, "");
            }
            e.wasInHitAnim = e.npc.IsInHitAnim();
            text = "";
            if(e.deadAt < 0 && !e.npc.GetVisibility())
            {
                text = "!hidden";
            }
            for(j = 0; j < e.fxWatch.Size(); j += 1)
            {
                if(e.deadAt < 0 && e.npc.IsEffectActive(e.fxWatch[j]))
                {
                    if(text != "")
                    {
                        text += ",";
                    }
                    text += NameToString(e.fxWatch[j]);
                }
            }
            if(e.deadAt < 0)
            {
                text = ShownEffects(e, text);
            }
            if(text != e.fxActive)
            {
                e.fxActive = text;
                fxChanges += 1;
                lastFx = text;
                LogSync("LF", e.netId, e.attackSeq, text);
                changed = true;
            }
        }
        return changed;
    }

    // A shared monster's status effects that show on it (CoopShowsEffect: burning, frozen, knocked down, ...) for its
    // copies, after its script effects: "!e<type>:<seconds>" each (EEffectType; its length as applied, -1 without an end)
    private function ShownEffects(e : r_CoopHostEnemy, text : string) : string
    {
        var buffs : array<CBaseGameplayEffect>;
        var piece : string;
        var i : int;

        buffs = e.npc.GetBuffs();
        for(i = 0; i < buffs.Size(); i += 1)
        {
            if(!buffs[i] || !CoopShowsEffect(buffs[i].GetEffectType()))
            {
                continue;
            }
            piece = "!e" + (int)buffs[i].GetEffectType() + ":";
            if(StrFindFirst(text, piece) >= 0)
            {
                continue;
            }
            if(StrFindFirst(e.fxActive, piece) < 0)
            {
                effectsListed += 1;
            }
            if(text != "")
            {
                text += ",";
            }
            text += piece + RoundF(buffs[i].GetInitialDurationAfterResists());
        }
        return text;
    }

    // A 3-state attack's end phase (a fugas' vomit, after its loop): its task sets the AttackEnd variable, with the end's
    // attack type; sent at once. Tests: its pose 0.5, 1, 1.5 and 2 s in (LP; members log their copy's, MP).
    private function PollGraphs(now : float) : bool
    {
        var e : r_CoopHostEnemy;
        var changed : bool;
        var i : int;

        for(i = 0; i < hostEnemies.Size(); i += 1)
        {
            e = hostEnemies[i];
            if(!e.npc || e.attackGraph == "")
            {
                continue;
            }
            if(e.graphPoses < 4 && now - e.attackTaskAt >= 0.5 * (e.graphPoses + 1))
            {
                e.graphPoses += 1;
                LogSync("LP", e.netId, e.attackSeq, IntToString(e.graphPoses) + "/" + PoseText(e.npc));
            }
            if(e.graphEnded)
            {
                continue;
            }
            if(e.npc.GetBehaviorVariable('AttackEnd') < 0.5)
            {
                e.graphStarted = true;
            }
            else if(e.graphStarted || !e.taskRunning)
            {
                e.graphEnded = true;
                e.graphEndType = (int)e.npc.GetBehaviorVariable('AttackType');
                LogSync("LG", e.netId, e.attackSeq, "end/" + e.graphEndType);
                changed = true;
            }
        }
        return changed;
    }

    // tests: its bones in model space, as PoseChecks takes them ("x,y,z;...")
    private function PoseText(npc : CNewNPC) : string
    {
        var toModel : Matrix;
        var v : Vector;
        var text : string;
        var b : int;

        toModel = MatrixGetInverted(npc.GetLocalToWorld());
        for(b = 1; b < 31; b += 2)
        {
            v = VecTransform(toModel, MatrixGetTranslation(npc.GetBoneWorldMatrixByIndex(b)));
            text += FloatToStringPrec(v.X, 2) + "," + FloatToStringPrec(v.Y, 2) + "," + FloatToStringPrec(v.Z, 2) + ";";
        }
        return text;
    }

    private function WatchTaskFx(e : r_CoopHostEnemy, task : CBTTaskAttack)
    {
        var threeState : CBTTask3StateAttack;

        threeState = (CBTTask3StateAttack)task;
        if(threeState)
        {
            WatchFx(e, threeState.playFXOnLoopStart);
        }
        WatchFx(e, task.fxOnDamageInstigated);
    }

    // a shared monster's teleport task may start: its vanishing and reappearing effects
    public function WatchTeleportFx(task : CBTTaskTeleport)
    {
        WatchNpcFx(task.GetNPC(), task.disappearfxName);
        WatchNpcFx(task.GetNPC(), task.appearFXName);
        WatchNpcFx(task.GetNPC(), task.additionalAppearFXName);
    }

    // an effect a tree task played on a shared monster (CBTTaskPlayEffect: Shaelmaar's digging, a bruxa's scream)
    public function WatchNpcFx(npc : CNewNPC, fx : name)
    {
        var e : r_CoopHostEnemy;

        if(!wasHost || !IsNameValid(fx))
        {
            return;
        }
        e = FindHostEnemyByNpc(npc);
        if(e)
        {
            WatchFx(e, fx);
        }
    }

    private function WatchFx(e : r_CoopHostEnemy, fx : name)
    {
        if(IsNameValid(fx) && !e.fxWatch.Contains(fx) && e.fxWatch.Size() < 8)
        {
            e.fxWatch.PushBack(fx);
        }
    }

    // "kind:param:anim:time": the move's kind ("" for other animated moves), its direction or type, its animation and
    // how far into it the monster is now (0.2.0 members take the text as an animation name that doesn't exist, which
    // plays nothing, as their slot actions did anyway)
    private function MoveText(e : r_CoopHostEnemy) : string
    {
        return e.moveKind + ":" + e.moveParam + ":" + NameToString(e.moveAnim) + ":"
            + FloatToStringPrec(e.moveStartTime + WO_Now() - e.moveNamedAt, 2);
    }

    private function AcksText() : string
    {
        var text : string;
        var i : int;

        text = "" + acks.Size();
        for(i = 0; i < acks.Size(); i += 1)
        {
            text += " " + acks[i].user + " " + acks[i].session + " " + acks[i].lastSeq;
        }
        return text;
    }

    private function TemplatesText(templates : array<string>) : string
    {
        var text : string;
        var i : int;

        text = "" + templates.Size();
        for(i = 0; i < templates.Size(); i += 1)
        {
            text += " " + templates[i];
        }
        return text;
    }

    public function CountSignVisual(type : ESignType)
    {
        while(signVisualsByType.Size() <= (int)type)
        {
            signVisualsByType.PushBack(0);
        }
        signVisualsByType[(int)type] += 1;
    }

    public function SignVisualsOf(type : ESignType) : int
    {
        if((int)type < signVisualsByType.Size())
        {
            return signVisualsByType[(int)type];
        }
        return 0;
    }

    // tests: zero the diagnostics between scenarios run in one game session
    public function ResetDiagnostics()
    {
        hitsSent = 0;
        hitsApplied = 0;
        puppetsSpawned = 0;
        puppetsKilled = 0;
        twinsBound = 0;
        spawnFailures = 0;
        lastError = "";
        lastHitFrac = 0;
        hurtsCaptured = 0;
        ghostHitsSeen = 0;
        hurtsApplied = 0;
        hurtsDodged = 0;
        hurtDamageTaken = 0;
        attacksSeen = 0;
        attacksPlayed = 0;
        attackPlayFailures = 0;
        puppetAttackEvents = 0;
        puppetOwnAttacks = 0;
        puppetWrongTargets = 0;
        puppetSameTasks = 0;
        puppetOtherTasks = 0;
        puppetSwingSwaps = 0;
        puppetSameAnims = 0;
        lastAttackTask = "";
        lastPuppetTask = "";
        spellSpawns = 0;
        lastFxSpawn = "";
        puppetFxTasks = 0;
        gateAsked = 0;
        gateHeldByMove = 0;
        gateOtherTask = 0;
        spellWrongTargets = 0;
        attackAnimsCompared = 0;
        slotAttacksPlayed = 0;
        slotAttacksRefused = 0;
        slotAttacksMissed = 0;
        slotCatchUps = 0;
        slotMovesPlayed = 0;
        slotDodgesParries = 0;
        slotMovesRefused = 0;
        attackFalseStarts = 0;
        puppetAttackQuickEnds = 0;
        projectilesMuted = 0;
        puppetDodgesSeen = 0;
        dodgesMirrored = 0;
        movesSeen = 0;
        lastMoveAnim = '';
        lastMoveKind = "";
        lastMoveTask = "";
        lastPuppetMoveAnim = '';
        moveAnimEvents = 0;
        tauntsMirrored = 0;
        puppetTauntsStarted = 0;
        parriesMirrored = 0;
        puppetParriesStarted = 0;
        movesAnimOnly = 0;
        moveTrace = "";
        movesPlayed = 0;
        movePlayFailures = 0;
        puppetMovesStarted = 0;
        puppetMovesAnimated = 0;
        puppetDodgesAnimated = 0;
        puppetMovesMissed = 0;
        puppetOwnMoves = 0;
        projectilesSeen = 0;
        hitEffectsSent = 0;
        ownEffectsSent = 0;
        ghostEffectsShown = 0;
        ghostEffectsEnded = 0;
        hurtsDroppedDead = 0;
        hurtsExpired = 0;
        hitSoundsPlayed = 0;
        fightStates = 0;
        scenesHeard = 0;
        waitsOffered = 0;
        waitsTaken = 0;
        sceneHurtsDropped = 0;
        sceneTargetsTurned = 0;
        questsBehind = 0;
        lastQuestBehind = "";
        rewardsShared = 0;
        rewardsApplied = 0;
        rewardsOwn = 0;
        rewardsHaggled = 0;
        rewardsRefused = 0;
        rewardsRepaid = 0;
        factsCorrected = 0;
        lastRewardApplied = '';
        rewardNames.Clear();
        rewardSeqs.Clear();
        rewardMults.Clear();
        rewardItemMults.Clear();
        gotRewards.Clear();
        gotRewardAt.Clear();
        gotRewardMarks.Clear();
        leaderGave.Clear();
        leaderGaveAt.Clear();
        leaderGaveMarks.Clear();
        leaderPaid.Clear();
        leaderOwed.Clear();
        factShareIds.Clear();
        factShareVals.Clear();
        behindTold.Clear();
        drops.Clear();
        dropsHere.Clear();
        fallen.Clear();
        dropsSent = 0;
        dropItemsSent = 0;
        dropsHeard = 0;
        dropsGiven = 0;
        dropItemsGiven = 0;
        lastDrop = "";
        lastDropNames = "";
        peopleHeard = 0;
        peopleListed = 0;
        peopleMissing = 0;
        peopleMissingNames = "";
        peopleMirrored = 0;
        peopleShared = 0;
        lastPeopleSend = 0;
        wasAlive = true;
        killsCredited = 0;
        puppetsTimedOut = 0;
        leaderSilences = 0;
        leaderSilentSince = 0;
        puppetsFreed = 0;
        puppetsLaidDown = 0;
        bodiesSettled = 0;
        bodiesLeftStanding = 0;
        puppetsSnapped = 0;
        puppetStep = 0;
        puppetAnimStep = 0;
        clocksFollowed = 0;
        signGestures = 0;
        signHands = 0;
        MenuClear();
        effectTypesHeld.Clear();
        localEffectsDropped = 0;
        heavyClaims = 0;
        horseHitsSeen = 0;
        hurtsMerged = 0;
        horseHurtsApplied = 0;
        hitEffectsApplied = 0;
        hitEffectsHeld = 0;
        signVisualsPlayed = 0;
        signVisualsActive = 0;
        signVisualsByType.Clear();
        quenShieldsShown = 0;
        quenHitsShown = 0;
        yrdenRunesShown = 0;
        lastSignVisual = "";
        assumeOldSigns = false;
        meleeHitsSent = 0;
        signHitsSent = 0;
        projectilesFired = 0;
        projectileFailures = 0;
        lastHurtDelay = 0;
        hitReactionsMirrored = 0;
        hitAnimsSeen = 0;
        hostMaxSwing = 0;
        puppetMaxSwing = 0;
        strideBone = "";
        puppetLocomotion = true;
        puppetLead = true;
        hurtWait = 0.2;
        pingLead = 0.15;
        leadMetres = 2.5;
        linkRtt = 0;
        pingsHeard = 0;
        hurtsNoSwing = 0;
        charmedShared = 0;
        charmedHurtsDropped = 0;
        woundsSeen = 0;
        woundsSent = 0;
        woundsApplied = 0;
        woundsUnknown = 0;
        hurtsRetimed = 0;
        hurtEffectsApplied = 0;
        directEffectsSent = 0;
        directEffectsApplied = 0;
        directEffectsHeld = 0;
        puppetEffectsDropped = 0;
        victimFxSent = 0;
        victimFxPlayed = 0;
        fxChanges = 0;
        fxMirrored = 0;
        lastFx = "";
        throwsSent = 0;
        throwCopies = 0;
        throwCopyFailures = 0;
        throwDamageDropped = 0;
        bombHitsSent = 0;
        boltHitsSent = 0;
        effectsListed = 0;
        effectsMirrored = 0;
        effectsMirrorHeld = 0;
        effectsMirrorEnded = 0;
        graphAttacksSeen = 0;
        graphAttacksPlayed = 0;
        graphAttacksRefused = 0;
        graphEndsPlayed = 0;
    }

    public function SetPuppetLocomotion(on : bool)
    {
        puppetLocomotion = on;
    }

    // the tests measure both ways round: no lead and no waiting is what a copy used to do
    public function SetSyncLeadForTest(lead : bool, wait : float)
    {
        puppetLead = lead;
        hurtWait = wait;
        if(!lead)
        {
            pingLead = 0;
        }
    }

    // the two caps on the lead, measured against each other: seconds of the trip, and metres of overshoot
    public function SetLeadCapsForTest(seconds : float, metres : float)
    {
        pingLead = seconds;
        leadMetres = metres;
    }

    private function MeasureHostStrides(now : float)
    {
        var e : r_CoopHostEnemy;
        var i : int;

        for(i = 0; i < hostEnemies.Size(); i += 1)
        {
            e = hostEnemies[i];
            if(!e.npc || e.deadAt >= 0)
            {
                continue;
            }
            if(!e.stride)
            {
                e.stride = new r_CoopStride in this;
            }
            e.stride.Update(e.npc, e.stride.OwnSpeed(e.npc, now) > 1.0, now);
            hostMaxSwing = MaxF(hostMaxSwing, e.stride.maxSwing);
            strideBone = e.stride.boneLabel + "/" + e.stride.pelvis;
        }
    }

    private function FindHostEnemyByNpc(npc : CNewNPC) : r_CoopHostEnemy
    {
        var i : int;

        for(i = 0; i < hostEnemies.Size(); i += 1)
        {
            if(hostEnemies[i].npc == npc)
            {
                return hostEnemies[i];
            }
        }
        return NULL;
    }

    private function FindHostEnemy(netId : int) : r_CoopHostEnemy
    {
        var i : int;

        for(i = 0; i < hostEnemies.Size(); i += 1)
        {
            if(hostEnemies[i].netId == netId)
            {
                return hostEnemies[i];
            }
        }
        return NULL;
    }

    private function FindAck(user : string, memberSession : int) : r_CoopAck
    {
        var ack : r_CoopAck;
        var i : int;

        for(i = 0; i < acks.Size(); i += 1)
        {
            if(acks[i].user == user)
            {
                if(acks[i].session != memberSession)
                {
                    // Session ids are random, not ordered. A late packet must not revive an old session.
                    if(acks[i].retiredSessions.Contains(memberSession))
                    {
                        return NULL;
                    }
                    acks[i].retiredSessions.PushBack(acks[i].session);
                    acks[i].session = memberSession;
                    acks[i].lastSeq = 0;
                }
                return acks[i];
            }
        }

        ack = new r_CoopAck in this;
        ack.user = user;
        ack.session = memberSession;
        acks.PushBack(ack);
        return ack;
    }

    // "hit leader epoch session hurtAck count {seq netId fraction}": all hits the member has not seen
    // acknowledged yet, and the last hurt it applied
    private function OnHits(sender : string, count : int)
    {
        var client : r_MultiplayerClient;
        var ack : r_CoopAck;
        var effects : array<int>;
        var lengths : array<float>;
        var piece : string;
        var n, i, j, idx, seq, effectCount, reaction : int;

        client = theGame.r_getMultiplayerClient();
        if(count < 6 || WO_Str(1) != client.getUsername() || StringToInt(WO_Str(2), 0) != epoch || !IsMyPartyMember(sender))
        {
            return;
        }

        ack = FindAck(sender, StringToInt(WO_Str(3), 0));
        if(!ack)
        {
            return;
        }
        PruneHurts(sender, StringToInt(WO_Str(4), 0));
        n = StringToInt(WO_Str(5), 0);
        idx = 6;
        // "seq netId frac effectCount {effect}" per hit; an effect put on without a hit is "effect:seconds"
        for(i = 0; i < n && idx + 3 < count; i += 1)
        {
            seq = StringToInt(WO_Str(idx), 0);
            effectCount = StringToInt(WO_Str(idx + 3), 0);
            effects.Clear();
            lengths.Clear();
            reaction = -1;
            for(j = 0; j < effectCount && idx + 4 + j < count; j += 1)
            {
                piece = WO_Str(idx + 4 + j);
                if(StrBeginsWith(piece, "r:"))
                {
                    reaction = StringToInt(StrAfterFirst(piece, ":"), 0);
                }
                else if(StrFindFirst(piece, ":") >= 0)
                {
                    effects.PushBack(StringToInt(StrBeforeFirst(piece, ":"), 0));
                    lengths.PushBack(StringToFloat(StrAfterFirst(piece, ":"), 0));
                }
                else
                {
                    effects.PushBack(StringToInt(piece, 0));
                    lengths.PushBack(0);
                }
            }
            if(seq > ack.lastSeq)
            {
                ApplyHit(sender, StringToInt(WO_Str(idx + 1), 0), StringToFloat(WO_Str(idx + 2), 0), effects, lengths, reaction);
                ack.lastSeq = seq;
            }
            idx += 4 + effectCount;
        }
    }

    private function ApplyHit(sender : string, netId : int, frac : float, effects : array<int>, lengths : array<float>, reaction : int)
    {
        var e : r_CoopHostEnemy;
        var action : W3DamageAction;
        var attacker : CActor;
        var difficultyMult, length : float;
        var i : int;

        e = FindHostEnemy(netId);
        if(!e || !e.npc || !e.npc.IsAlive() || (frac <= 0 && effects.Size() == 0))
        {
            return;
        }

        attacker = GhostOf(sender);

        // the damage processor scales an NPC attacker's damage by the NPC difficulty multiplier (3.3x was
        // measured); the member's game already applied its own stats, so divide that back out
        difficultyMult = 1;
        if(attacker && !attacker.IgnoresDifficultySettings())
        {
            difficultyMult = CalculateAttributeValue(attacker.GetAttributeValue(theGame.params.DIFFICULTY_DMG_MULTIPLIER));
            if(difficultyMult <= 0)
            {
                difficultyMult = 1;
            }
        }

        // its reaction as the member's hit had it (a heavy blow staggers, a burning tick none); light from an older member
        if(reaction < 0 || reaction > (int)EHRT_LightClose)
        {
            reaction = (int)EHRT_Light;
        }
        if(reaction == (int)EHRT_Heavy)
        {
            heavyClaims += 1;
        }
        action = new W3DamageAction in theGame.damageMgr;
        action.Initialize(attacker, e.npc, theGame, "W3Coop", (EHitReactionType)reaction, CPS_Undefined, false, false, false, false);
        if(frac > 0)
        {
            action.AddDamage(theGame.params.DAMAGE_NAME_DIRECT, MinF(frac, 1) * e.npc.GetMaxHealth() / difficultyMult);
        }
        // its own resistances decide whether they take hold; processed also without damage, as Aard's are
        for(i = 0; i < effects.Size(); i += 1)
        {
            length = 0;
            if(i < lengths.Size())
            {
                length = lengths[i];
            }
            if(length != 0)
            {
                action.AddEffectInfo((EEffectType)effects[i], length);
            }
            else
            {
                action.AddEffectInfo((EEffectType)effects[i]);
            }
        }
        if(effects.Size() > 0)
        {
            action.SetProcessBuffsIfNoDamage(true);
        }
        hitEffectsApplied += effects.Size();
        action.SetCannotReturnDamage(true);
        theGame.damageMgr.ProcessAction(action);
        delete action;
        for(i = 0; i < effects.Size(); i += 1)
        {
            if(e.npc.HasBuff((EEffectType)effects[i]))
            {
                hitEffectsHeld += 1;
                if(!effectTypesHeld.Contains(effects[i]))
                {
                    effectTypesHeld.PushBack(effects[i]);
                }
            }
        }
        hitsApplied += 1;
    }

    private function IsMyPartyMember(user : string) : bool
    {
        var client : r_MultiplayerClient;
        var globals : array<r_RemotePlayer>;
        var i : int;

        client = theGame.r_getMultiplayerClient();
        globals = client.getGlobalPlayers();
        for(i = 0; i < globals.Size(); i += 1)
        {
            if(globals[i] && globals[i].username == user)
            {
                return globals[i].inParty && globals[i].joinedParty == client.getUsername();
            }
        }
        return false;
    }

    // the player behind an actor: this game's Geralt or another player's character here; "" for anyone else
    private function UserOf(actor : CActor) : string
    {
        var players : array<r_RemotePlayer>;
        var i : int;

        if(actor && actor == thePlayer)
        {
            return theGame.r_getMultiplayerClient().getUsername();
        }
        players = theGame.r_getMultiplayerClient().getPlayers();
        for(i = 0; actor && i < players.Size(); i += 1)
        {
            if(players[i] && players[i].ghost == actor)
            {
                return players[i].username;
            }
        }
        return "";
    }

    private function GhostOf(user : string) : CActor
    {
        var players : array<r_RemotePlayer>;
        var i : int;

        players = theGame.r_getMultiplayerClient().getPlayers();
        for(i = 0; i < players.Size(); i += 1)
        {
            if(players[i] && players[i].username == user)
            {
                return players[i].ghost;
            }
        }
        return NULL;
    }

    // Party members' ghosts join the player's attitude group and become gameplay-visible, so this game's
    // monsters attack them as they would the leader (they stay invulnerable). Undone when they leave.
    private function ArmGhosts(client : r_MultiplayerClient)
    {
        var players : array<r_RemotePlayer>;
        var wanted : array<CActor>;
        var ghost : CActor;
        var i : int;

        players = client.getPlayers();
        for(i = 0; i < players.Size(); i += 1)
        {
            if(players[i] && players[i].ghost && IsMyPartyMember(players[i].username))
            {
                // monsters go for a rider's horse (Witcher Online hides its own from gameplay): a target only while
                // ridden, not where its rider left it
                if(players[i].horse)
                {
                    players[i].horse.SetGameplayVisibility(players[i].isMounted && players[i].isAlive);
                }
                // a dead member's character is left alone until it is back (its game shows the death screen, then
                // loads a save), and so is one watching a cutscene, who cannot fight back or dodge
                if(players[i].isAlive && !players[i].inScene)
                {
                    wanted.PushBack(players[i].ghost);
                }
                else
                {
                    DropHurtsOf(players[i].username);
                }
            }
            else if(players[i] && players[i].horse)
            {
                players[i].horse.SetGameplayVisibility(false);  // (no longer in the party)
            }
        }

        for(i = armedGhosts.Size() - 1; i >= 0; i -= 1)
        {
            if(!wanted.Contains(armedGhosts[i]))
            {
                Disarm(armedGhosts[i]);
                armedGhosts.Erase(i);
            }
        }

        for(i = 0; i < wanted.Size(); i += 1)
        {
            ghost = wanted[i];
            if(!armedGhosts.Contains(ghost))
            {
                ghost.SetTemporaryAttitudeGroup(thePlayer.GetAttitudeGroup(), AGP_Default);
                armedGhosts.PushBack(ghost);
            }
            // Witcher Online hides ghosts from gameplay again in some states (e.g. mounting)
            ghost.SetGameplayVisibility(true);
        }
    }

    // a member: the leader's character too, so that puppets can go for it when their own AI plays the leader's monster's
    // attacks on the leader (PlayAttack)
    private function ArmLeaderGhost()
    {
        var ghost : CActor;

        ghost = GhostOf(leaderName);
        if(!ghost)
        {
            return;
        }
        if(!armedGhosts.Contains(ghost))
        {
            ghost.SetTemporaryAttitudeGroup(thePlayer.GetAttitudeGroup(), AGP_Default);
            armedGhosts.PushBack(ghost);
        }
        ghost.SetGameplayVisibility(true);
    }

    private function Disarm(ghost : CActor)
    {
        if(ghost)
        {
            ghost.SetTemporaryAttitudeGroup('friendly_to_player', AGP_Default);
            ghost.SetGameplayVisibility(false);
        }
    }

    private function DisarmGhosts()
    {
        var i : int;

        for(i = 0; i < armedGhosts.Size(); i += 1)
        {
            Disarm(armedGhosts[i]);
        }
        armedGhosts.Clear();
    }

    private function GhostOwner(ghost : CActor) : string
    {
        var players : array<r_RemotePlayer>;
        var i : int;

        players = theGame.r_getMultiplayerClient().getPlayers();
        for(i = 0; i < players.Size(); i += 1)
        {
            if(players[i] && players[i].ghost == ghost && IsMyPartyMember(players[i].username))
            {
                return players[i].username;
            }
        }
        return "";
    }

    // Called for every damage action before it is processed; true drops it. On the leader, a shared
    // monster's hit on a member's ghost is recorded for that member, and ghosts' own AI deals no damage
    // (members' hits arrive as claims instead).
    public function OnBeforeDamage(act : W3DamageAction) : bool
    {
        var attacker, victim : CActor;
        var e : r_CoopHostEnemy;
        var user : string;
        var effectTick : bool;

        attacker = (CActor)act.attacker;
        victim = (CActor)act.victim;

        // a member's puppets only hurt it through the leader's hits
        if((CNewNPC)attacker && IsPuppet((CNewNPC)attacker) && act.GetBuffSourceName() != "W3CoopHurt")
        {
            return true;
        }
        // other players' bombs and shots only show here (ReplayThrow): their hits come as their claims
        if(attacker && attacker.HasTag('MPEntity') && ((CThrowable)act.causer || (W3AdvancedProjectile)act.causer))
        {
            throwDamageDropped += 1;
            return true;
        }

        if(!wasHost)
        {
            return false;
        }
        // ...and effects applied for a member's hit (burning) tick only in the member's world, which claims them
        if(attacker && attacker.HasTag('MPEntity') && (act.GetBuffSourceName() != "W3Coop" || act.IsDoTDamage()))
        {
            return true;
        }

        // (an effect's ticks, burning, tick in the member's own world; a task's, Shaelmaar's tornado, come from here)
        if(act.IsDoTDamage() && (CBaseGameplayEffect)act.causer)
        {
            effectTick = true;
        }
        if(victim && victim.HasTag('MPEntity') && !effectTick)
        {
            ghostHitsSeen += 1;
            e = FindHostEnemyByNpc((CNewNPC)attacker);
            user = GhostOwner(victim);
            if(e && user != "")
            {
                if(PlayerInScene(user))
                {
                    sceneHurtsDropped += 1;   // it cannot dodge or heal while it watches
                }
                else
                {
                    QueueHurt(user, e, act);
                }
            }
        }
        // a hit on a riding member's horse is a hit on the member; the horse here takes none
        else if(victim && victim.HasTag('wo_horse'))
        {
            e = FindHostEnemyByNpc((CNewNPC)attacker);
            user = HorseOwner(victim);
            if(e && user != "" && !effectTick)
            {
                horseHitsSeen += 1;
                QueueHurt(user, e, act, true);
            }
            return true;
        }
        return false;
    }

    // the party member riding this Witcher Online horse here, "" if none (or it is not ridden)
    private function HorseOwner(horse : CActor) : string
    {
        var players : array<r_RemotePlayer>;
        var i : int;

        players = theGame.r_getMultiplayerClient().getPlayers();
        for(i = 0; i < players.Size(); i += 1)
        {
            if(players[i] && players[i].horse == horse && players[i].isMounted && IsMyPartyMember(players[i].username))
            {
                return players[i].username;
            }
        }
        return "";
    }

    private function QueueHurt(user : string, e : r_CoopHostEnemy, act : W3DamageAction, optional viaHorse : bool)
    {
        var dts : array<SRawDamage>;
        var effects : array<EEffectType>;
        var h : r_CoopHurt;
        var i : int;

        // A monster this Geralt has charmed fights for the party, so it does not get to hurt the party: its
        // swing can still catch a member's character standing in the way (the game lets an attack hit a charmed
        // actor's friends), and that used to be sent on as damage the member had no idea the cause of.
        if(e.npc && e.npc.HasBuff(EET_AxiiGuardMe))
        {
            charmedHurtsDropped += 1;
            return;
        }
        h = new r_CoopHurt in this;
        h.viaHorse = viaHorse;
        act.GetEffectTypes(effects);
        for(i = 0; i < effects.Size(); i += 1)
        {
            h.effects.PushBack((int)effects[i]);
        }
        act.GetDTs(dts);
        for(i = 0; i < dts.Size(); i += 1)
        {
            if(dts[i].dmgVal > 0)
            {
                h.types.PushBack(dts[i].dmgType);
                h.values.PushBack(dts[i].dmgVal);
            }
        }
        if(h.types.Size() == 0)
        {
            return;
        }

        h.hitReaction = (int)act.GetHitReactionType();
        AddHurt(h, user, e);
        hurtsCaptured += 1;
        if(act.IsDoTDamage())
        {
            LogSync("LU", e.netId, e.attackSeq, user + "/tick");
        }
    }

    private function AddHurt(h : r_CoopHurt, user : string, e : r_CoopHostEnemy)
    {
        var now : float;
        var i : int;

        if(!UserAlive(user))
        {
            hurtsDroppedDead += 1;
            return;
        }
        // one swing that struck a riding member and its horse in the same moment lands once (a damage hit; the
        // effects a task puts straight on the ghost come on their own; two rocks of a volley both land)
        now = WO_Now();
        if(!h.direct)
        {
            for(i = 0; i < hurts.Size(); i += 1)
            {
                if(hurts[i].user == user && hurts[i].netId == e.netId && hurts[i].attackSeq == e.attackSeq && !hurts[i].direct
                    && hurts[i].viaHorse != h.viaHorse && now - hurts[i].queuedAt < 0.1)
                {
                    hurtsMerged += 1;
                    hurts[i].viaHorse = true;  // (the swing's target was the horse)
                    return;
                }
            }
        }
        h.queuedAt = now;
        h.user = user;
        h.seq = nextHurtSeq;
        h.netId = e.netId;
        h.attackSeq = e.attackSeq;
        h.hitAnimTime = e.hitAnimTime;
        nextHurtSeq += 1;
        hurts.PushBack(h);
        if(hurts.Size() > 16)
        {
            hurts.Erase(0);
        }
        nextHurtSendAt = 0;
    }

    // A shared monster's task put an effect straight on a member's ghost, not through a hit (a fugas' burning vomit, a
    // charge's stagger): it goes as a hurt of its own. The same again within a second (a task re-applies it while the
    // ghost doesn't keep it) goes once.
    public function OnGhostEffect(ghost : CActor, params : SCustomEffectParams)
    {
        var e : r_CoopHostEnemy;
        var h : r_CoopHurt;
        var user, key : string;
        var now : float;

        if(!wasHost || params.effectType == EET_Undefined)
        {
            return;
        }
        e = FindHostEnemyByNpc((CNewNPC)params.creator);
        user = GhostOwner(ghost);
        if(!e || user == "")
        {
            return;
        }
        now = WO_Now();
        key = user + ":" + IntToString((int)params.effectType);
        if(key == e.directKey && now - e.directAt < 1.0)
        {
            return;
        }
        e.directKey = key;
        e.directAt = now;

        h = new r_CoopHurt in this;
        h.direct = true;
        h.effects.PushBack((int)params.effectType);
        h.duration = params.duration;
        h.valueAdd = params.effectValue.valueAdditive;
        h.valueMul = params.effectValue.valueMultiplicative;
        AddHurt(h, user, e);
        directEffectsSent += 1;
        LogSync("LD", e.netId, e.attackSeq, user + "/" + IntToString((int)params.effectType));
    }

    // A shared monster's hit played its task's effect on a member's ghost (a fugas' fire, a lightning's sparks): the
    // hit was queued as it was processed, just before, and carries it.
    public function OnVictimFx(npc : CNewNPC, victim : CActor, fx : name)
    {
        var e : r_CoopHostEnemy;
        var user : string;
        var i : int;

        if(!wasHost || !victim || !victim.HasTag('MPEntity'))
        {
            return;
        }
        e = FindHostEnemyByNpc(npc);
        user = GhostOwner(victim);
        if(!e || user == "")
        {
            return;
        }
        for(i = hurts.Size() - 1; i >= 0; i -= 1)
        {
            if(hurts[i].user == user && hurts[i].netId == e.netId && !hurts[i].direct)
            {
                if(hurts[i].attackSeq == e.attackSeq && !IsNameValid(hurts[i].victimFx))
                {
                    hurts[i].victimFx = fx;
                    victimFxSent += 1;
                }
                return;
            }
        }
    }

    // a player's last word on being alive (true for one this game doesn't know)
    private function UserAlive(user : string) : bool
    {
        var players : array<r_RemotePlayer>;
        var i : int;

        players = theGame.r_getMultiplayerClient().getPlayers();
        for(i = 0; i < players.Size(); i += 1)
        {
            if(players[i] && players[i].username == user)
            {
                return players[i].isAlive;
            }
        }
        return true;
    }

    // hurts still waiting for a member who died: they would land after its respawn
    private function DropHurtsOf(user : string)
    {
        var i : int;

        for(i = hurts.Size() - 1; i >= 0; i -= 1)
        {
            if(hurts[i].user == user)
            {
                hurts.Erase(i);
                hurtsDroppedDead += 1;
            }
        }
    }

    private function PruneHurts(user : string, lastSeq : int)
    {
        var i : int;

        for(i = hurts.Size() - 1; i >= 0; i -= 1)
        {
            if(hurts[i].user == user && hurts[i].seq <= lastSeq)
            {
                hurts.Erase(i);
            }
        }
    }

    // "hurt epoch count {user seq netId hitReaction attackSeq hitAnimTime types {type value} effects {effect}}": every
    // hurt not yet acknowledged. An effect is its EEffectType, "type:duration:add:mul" for one put straight on the ghost
    // (no damage types then), or "fx:name" for the effect played on the ghost as the hit landed.
    private function SendHurts(now : float)
    {
        var text : string;
        var h : r_CoopHurt;
        var i, j, n : int;

        if((hurts.Size() == 0 && lastHurtSentCount == 0) || !DueNow(now, nextHurtSendAt, sendInterval))
        {
            return;
        }

        // A hit nobody could be told about for two seconds is no longer the hit that happened: it would land in
        // a world that has moved on - above all on a member that died and has just come back, where a queue of
        // them used to arrive together and kill it again.
        for(i = hurts.Size() - 1; i >= 0; i -= 1)
        {
            if(now - hurts[i].queuedAt > 2.0)
            {
                hurts.Erase(i);
                hurtsExpired += 1;
            }
        }
        text = "coop hurt " + epoch + " " + hurts.Size();
        for(i = 0; i < hurts.Size(); i += 1)
        {
            h = hurts[i];
            text += " " + h.user + " " + h.seq + " " + h.netId + " " + h.hitReaction + " " + h.attackSeq
                + " " + FloatToStringPrec(h.hitAnimTime, 2) + " " + h.types.Size();
            for(j = 0; j < h.types.Size(); j += 1)
            {
                text += " " + NameToString(h.types[j]) + " " + FloatToStringPrec(h.values[j], 2);
            }
            n = h.effects.Size();
            if(IsNameValid(h.victimFx))
            {
                n += 1;
            }
            if(h.viaHorse)
            {
                n += 1;
            }
            text += " " + n;
            for(j = 0; j < h.effects.Size(); j += 1)
            {
                text += " " + h.effects[j];
                if(h.direct)
                {
                    text += ":" + FloatToStringPrec(h.duration, 2) + ":" + FloatToStringPrec(h.valueAdd, 3) + ":"
                        + FloatToStringPrec(h.valueMul, 3);
                }
            }
            if(IsNameValid(h.victimFx))
            {
                text += " fx:" + NameToString(h.victimFx);
            }
            if(h.viaHorse)
            {
                text += " h";
            }
        }
        WO_Send(text);
        lastHurtSentCount = hurts.Size();
    }

    // A shared monster started (AET_DurationStart) or finished (AET_DurationEnd, where the hit is processed) an
    // attack's hit window. An attack task that started (OnAttackTask) is already sent: this only adds the animation and
    // hit time. Any other (e.g. a counter-attack from its parry task) is sent here.
    public function OnEnemyAttack(npc : CNewNPC, eventType : EAnimationEventType, animInfo : SAnimationEventAnimInfo)
    {
        var e : r_CoopHostEnemy;
        var p : r_CoopPuppet;
        var hitAnim : name;

        if(!wasHost)
        {
            // a member: the attack animation really plays on the puppet (its own attack events fire), soon after the
            // leader's attack was mirrored (an attack started late in the 1.1 s window reaches its hit window up to a
            // second later; after a move under way, the window opens later); any other is an attack of the puppet's own AI
            p = FindPuppetByNpc(npc);
            if(eventType == AET_DurationStart && p && WO_Now() - p.attackFrom < 3.5)
            {
                puppetAttackEvents += 1;
                if(npc.GetTarget() != p.attackActor)
                {
                    puppetWrongTargets += 1;
                }
                if(p.puppetAnimText == "")
                {
                    LogSync("MA", p.netId, p.attackSeq, NameToString(GetAnimNameFromEventAnimInfo(animInfo)));
                    p.puppetAnimText = NameToString(GetAnimNameFromEventAnimInfo(animInfo));
                    CompareAttackAnims(p);
                }
            }
            else if(eventType == AET_DurationStart && p
                && NameToString(GetAnimNameFromEventAnimInfo(animInfo)) != CoopAnimOf(p.slotAnim)
                && !GraphOnGoing(p))
            {
                // (not the leader's animation on its slot: a move can have hit windows, Shaelmaar's digging; nor the
                // leader's 3-state attack on its graph: a troll's rage hits all along its loop)
                puppetOwnAttacks += 1;
            }
            return;
        }
        e = FindHostEnemyByNpc(npc);
        if(!e)
        {
            return;
        }

        if(eventType == AET_DurationStart)
        {
            if(e.pendingTask != "" && AnimOfThisAttack(e, animInfo))
            {
                CommitAttack(e);
            }
            // a new attack (one without a task: a counter from its parry task), unless its task runs, or ended but this is
            // still its animation (a bear's task can end before its hit window)
            hitAnim = GetAnimNameFromEventAnimInfo(animInfo);
            if(!e.taskRunning && (WO_Now() - e.attackTaskAt > 2.5
                || (IsNameValid(e.attackAnim) && e.attackAnim != hitAnim) || !AnimOfThisAttack(e, animInfo)))
            {
                e.attackSeq += 1;
                e.attackTask = "";
                e.attackGraph = "";
                attacksSeen += 1;
                LogSync("L", e.netId, e.attackSeq, "-");
            }
            if(e.windowSeq != e.attackSeq)
            {
                e.windowSeq = e.attackSeq;
                LogSync("LA", e.netId, e.attackSeq, NameToString(GetAnimNameFromEventAnimInfo(animInfo)));
            }
            PoseLearn(e, hitAnim);
            NextPhase(e, 'HitWindow', animInfo);
            // the hit window's animation is the attack's (an early name can be another's), unless it is the previous
            // swing's, still blending out (some graphs start the swing before its task, so an unnamed attack takes it)
            if(e.attackAnim != hitAnim && (!IsNameValid(e.attackAnim) || e.attackTask == "" || AnimOfThisAttack(e, animInfo)))
            {
                e.attackAnimAt = GetLocalAnimTimeFromEventAnimInfo(animInfo);
                e.attackNamedAt = WO_Now();
                e.attackAnim = GetAnimNameFromEventAnimInfo(animInfo);
                HostSend();
                nextHostSendAt = WO_Now() + HostInterval();
            }
            // the target can be momentarily unset: then still the last player it went for
            if(UserOf(npc.GetTarget()) != "")
            {
                e.attackTarget = UserOf(npc.GetTarget());
            }
            e.hitAnimTime = GetLocalAnimTimeFromEventAnimInfo(animInfo);
            nextHostSendAt = 0;  // send it now, not when the next snapshot comes due
        }
        else if(eventType == AET_DurationEnd)
        {
            e.hitAnimTime = GetLocalAnimTimeFromEventAnimInfo(animInfo);
        }
    }

    // An attack task (CBTTaskAttack and its many kinds: swings, charges, spells, signs, summons, projectiles) started
    // (`active`) or ended. It counts once it really plays (CommitAttack, ConfirmPuppetTask): a task whose animation
    // event the graph refuses ends at once and starts again the next frame (a bear between its attacks, a human copy).
    // On the leader it is sent then, with which task it is (CoopAttackId), so members' copies make the same attack,
    // also when it has no hit window (a spell that only spawns its area effect). On a member, it tells whether the
    // puppet took the leader's attack.
    public function OnAttackTask(task : CBTTaskAttack, active : bool)
    {
        var e : r_CoopHostEnemy;
        var p : r_CoopPuppet;
        var npc : CNewNPC;

        npc = task.GetNPC();
        if(!wasHost)
        {
            p = FindPuppetByNpc(npc);
            if(!p)
            {
                return;
            }
            if(active)
            {
                p.taskPending = task.CoopAttackId();
                p.taskPendingAt = WO_Now();
                p.taskPendingFrames = 0;
                return;
            }
            if(p.taskPending != "")
            {
                p.taskPending = "";
                return;
            }
            if(p.attackRunningSince >= 0 && WO_Now() - p.attackRunningSince < 0.5)
            {
                puppetAttackQuickEnds += 1;
            }
            p.attackRunningSince = -1;
            return;
        }
        e = FindHostEnemyByNpc(npc);
        if(!e)
        {
            return;
        }
        if(!active && e.pendingTask != "")
        {
            e.pendingTask = "";
            attackFalseStarts += 1;
        }
        else if(!active)
        {
            e.taskRunning = false;
            // a hit ended it (an attack can also go on through a hit): members' copies stop it too
            if(WO_Now() - e.lastHitAt < 0.5 && !e.attackCut)
            {
                e.attackCut = true;
                LogSync("LC", e.netId, e.attackSeq, "-");
                HostSend();
                nextHostSendAt = WO_Now() + HostInterval();
            }
        }
        else
        {
            e.pendingTask = task.CoopAttackId();
            e.pendingAt = WO_Now();
            e.pendingWall = WO_ClockMs();
            e.pendingFrames = 0;
            e.earlyLogged = 0;
            e.pendingGraph = CoopGraphText(task);
            WatchTaskFx(e, task);
        }
    }

    // A 3-state attack (a troll's rage) runs through phases: start, a loop (as long as its task decides), end. An event
    // of a phase that just began (its own time under 0.35 s) names it, and a loop's restart (its time back to the
    // start) counts it, both sent at once for the puppet to play in turn.
    private function NextPhase(e : r_CoopHostEnemy, eventName : name, animInfo : SAnimationEventAnimInfo)
    {
        var anim : name;
        var animTime : float;

        if(!e.taskRunning || !CoopPhasedAttack(e.attackTask) || !IsNameValid(e.attackAnim))
        {
            return;
        }
        anim = GetAnimNameFromEventAnimInfo(animInfo);
        animTime = GetLocalAnimTimeFromEventAnimInfo(animInfo);
        if(anim == e.attackAnim)
        {
            if(animTime + 0.2 < e.phaseTime)
            {
                e.attackLoop += 1;
                e.attackAnimAt = animTime;
                e.attackNamedAt = WO_Now();
                LogSync("LE", e.netId, e.attackSeq, NameToString(anim) + "#" + e.attackLoop + "/" + NameToString(eventName));
                HostSend();
                nextHostSendAt = WO_Now() + HostInterval();
            }
            e.phaseTime = animTime;
            return;
        }
        if(animTime > 0.35 || anim == e.prevPhase || !CoopActionAnim(anim))
        {
            return;
        }
        e.prevPhase = e.attackAnim;
        e.attackAnim = anim;
        e.attackLoop = 0;
        e.attackAnimAt = animTime;
        e.phaseTime = animTime;
        e.attackNamedAt = WO_Now();
        LogSync("LE", e.netId, e.attackSeq, NameToString(anim) + "/phase " + NameToString(eventName));
        HostSend();
        nextHostSendAt = WO_Now() + HostInterval();
    }

    // An animation that started with the current (or pending) attack: its own time is at most the time since the
    // attack's task started (0.35 s leeway: some graphs start a swing a little before its task, a katakan's by 0.2 s),
    // and it isn't the one that played before (still blending out).
    private function AnimOfThisAttack(e : r_CoopHostEnemy, animInfo : SAnimationEventAnimInfo) : bool
    {
        var start, now : float;

        now = WO_Now();
        start = e.attackTaskAt;
        if(e.pendingTask != "")
        {
            start = e.pendingAt;
        }
        if(GetLocalAnimTimeFromEventAnimInfo(animInfo) > now - start + 0.35)
        {
            return false;
        }
        return GetAnimNameFromEventAnimInfo(animInfo) != e.preAnim || now - e.preAnimAt >= 1.5;
    }

    // A shared monster's attack task really started: its first animation event, its hit window, or still running two
    // frames later (CommitDueAttacks). A new attack for members, timed from the task's start.
    private function CommitAttack(e : r_CoopHostEnemy)
    {
        e.attackSeq += 1;
        e.attackTask = e.pendingTask;
        e.attackTaskAt = e.pendingAt;
        e.taskRunning = true;
        e.pendingTask = "";
        LogSync("L", e.netId, e.attackSeq, e.attackTask, e.pendingWall);
        e.attackAnim = '';
        e.attackLoop = 0;
        e.phaseTime = 0;
        e.prevPhase = '';
        e.poseChecks = 0;
        e.attackCut = false;
        e.hitAnimTime = 0;
        e.attackGraph = e.pendingGraph;
        e.graphStarted = false;
        e.graphEnded = false;
        e.graphPoses = 0;
        if(e.attackGraph != "")
        {
            graphAttacksSeen += 1;
            LogSync("LG", e.netId, e.attackSeq, e.attackGraph);
        }
        if(UserOf(e.npc.GetTarget()) != "")
        {
            e.attackTarget = UserOf(e.npc.GetTarget());
        }
        attacksSeen += 1;
        lastAttackTask = e.attackTask;
    }

    // attack tasks still running two frames (and 50 ms) after they started, without an animation event yet
    private function CommitDueAttacks(now : float) : bool
    {
        var i : int;
        var committed : bool;

        for(i = 0; i < hostEnemies.Size(); i += 1)
        {
            if(hostEnemies[i].pendingTask != "")
            {
                hostEnemies[i].pendingFrames += 1;
                if(hostEnemies[i].pendingFrames >= 2 && now - hostEnemies[i].pendingAt >= 0.05)
                {
                    CommitAttack(hostEnemies[i]);
                    committed = true;
                }
            }
        }
        return committed;
    }

    // a puppet's own attack task plays (see OnAttackTask): its idle tree waits for it to end (a spell's loop runs for
    // seconds, its effect comes late), and whether it took the leader's attack is counted
    private function ConfirmPuppetTask(p : r_CoopPuppet)
    {
        var id : string;

        id = p.taskPending;
        p.taskPending = "";
        p.attackRunningSince = p.taskPendingAt;
        LogSync("M", p.netId, p.attackSeq, id);
        if(p.attackTask == "" || p.attackTaskTaken)
        {
            return;
        }
        p.attackTaskTaken = true;
        if(id == p.attackTask)
        {
            puppetSameTasks += 1;
            lastPuppetTask = id;
        }
        else if(StrBeforeFirst(p.attackTask, ":") == "CBTTaskAttack" && StrBeforeFirst(id, ":") == "CBTTaskAttack")
        {
            puppetSwingSwaps += 1;  // another plain swing (see PuppetAttackAllowed)
        }
        else
        {
            puppetOtherTasks += 1;
            lastPuppetTask = p.attackTask + "->" + id;
        }
    }

    // An animation event while an attack task runs. On the leader the first commits the attack and names its
    // animation, sent at once so members' copies start it nearly together (the hit window, which names it for sure,
    // opens much later). On a member it shows the puppet's own task plays.
    public function OnAttackAnimEvent(task : CBTTaskAttack, eventName : name, animInfo : SAnimationEventAnimInfo)
    {
        var e : r_CoopHostEnemy;
        var p : r_CoopPuppet;

        if(!wasHost)
        {
            p = FindPuppetByNpc(task.GetNPC());
            if(p && p.taskPending != "")
            {
                ConfirmPuppetTask(p);
            }
            return;
        }
        e = FindHostEnemyByNpc(task.GetNPC());
        if(e)
        {
            NextPhase(e, eventName, animInfo);
        }
        // tests: what an attack still unnamed gets (task class, animation, event, its age)
        if(e && !IsNameValid(e.attackAnim) && e.earlyLogged < 6)
        {
            e.earlyLogged += 1;
            LogSync("LT", e.netId, e.attackSeq, task.CoopAttackId() + "/" + NameToString(GetAnimNameFromEventAnimInfo(animInfo)) + "/"
                + NameToString(eventName) + "/" + FloatToStringPrec(GetLocalAnimTimeFromEventAnimInfo(animInfo), 2) + "/"
                + FloatToStringPrec(WO_Now() - e.attackTaskAt, 2));
        }
        if(!e || !AnimOfThisAttack(e, animInfo))
        {
            return;
        }
        if(e.pendingTask != "")
        {
            CommitAttack(e);
        }
        NameAttack(e, eventName, animInfo);
    }

    // the attack's animation, named by one of its events (within 2 s: a troll's throw has none before 1.1 s, a giant's
    // slam before 1 s; and not moving about: a task can start with a run or strafe): sent right now, not on the next
    // frame's tick
    private function NameAttack(e : r_CoopHostEnemy, eventName : name, animInfo : SAnimationEventAnimInfo)
    {
        if(IsNameValid(e.attackAnim) || WO_Now() - e.attackTaskAt > 2.0
            || !CoopActionAnim(GetAnimNameFromEventAnimInfo(animInfo)))
        {
            return;
        }
        e.attackAnim = GetAnimNameFromEventAnimInfo(animInfo);
        e.attackAnimAt = GetLocalAnimTimeFromEventAnimInfo(animInfo);
        e.phaseTime = e.attackAnimAt;
        e.attackNamedAt = WO_Now();
        LogSync("LE", e.netId, e.attackSeq, NameToString(e.attackAnim) + "/" + NameToString(eventName));
        PoseLearn(e, e.attackAnim);
        HostSend();
        nextHostSendAt = WO_Now() + HostInterval();
    }

    // Enum animation events of the monster itself (OnEnumAnimEvent): many swings have no event for the attack task
    // before their hit window, but turn to the target early ('RotateEvent': at once in a human's swings, 0.2 s into an
    // arachas' that hits at 0.3 s). An animation that started with the attack (not the one playing before it, still
    // blending out) names it. Sound and footstep events, often earlier still, never reach scripts.
    public function OnEarlyAnimEvent(npc : CNewNPC, eventName : name, animInfo : SAnimationEventAnimInfo)
    {
        var e : r_CoopHostEnemy;
        var anim : name;
        var now, animTime : float;

        if(!wasHost || !npc)
        {
            return;
        }
        e = FindHostEnemyByNpc(npc);
        if(!e)
        {
            return;
        }
        now = WO_Now();
        anim = GetAnimNameFromEventAnimInfo(animInfo);
        animTime = GetLocalAnimTimeFromEventAnimInfo(animInfo);
        if(e.pendingTask == "" && !e.taskRunning && now - e.attackTaskAt > 2.5)
        {
            e.preAnim = anim;
            e.preAnimAt = now;
            return;
        }
        NextPhase(e, eventName, animInfo);
        if(e.earlyLogged < 2)
        {
            e.earlyLogged += 1;
            LogSync("LV", e.netId, e.attackSeq, NameToString(anim) + "/" + NameToString(eventName) + "/"
                + FloatToStringPrec(animTime, 2));
        }
        if(!AnimOfThisAttack(e, animInfo))
        {
            return;
        }
        if(e.pendingTask != "")
        {
            CommitAttack(e);
        }
        NameAttack(e, eventName, animInfo);
    }


    // One of its other animated moves (a behavior-tree task that plays an animation: dodge, jump back, taunt,
    // shot, ...); every animation event of it arrives here, a new one is a new name or a restart.
    // A shared monster shot a projectile (arrow, bolt, spit, boulder, ...).
    public function OnEnemyProjectile(proj : W3AdvancedProjectile, angle : float, speed : float, target : Vector, range : float)
    {
        var e : r_CoopHostEnemy;

        if(!wasHost)
        {
            return;
        }
        e = FindHostEnemyByNpc(ShooterOf(proj));
        if(!e)
        {
            return;
        }
        e.projSeq += 1;
        e.projAt = WO_Now();
        e.projTemplate = proj.GetReadableName();
        e.projFrom = proj.GetWorldPosition();
        e.projTo = target;
        e.projAngle = angle;
        e.projSpeed = speed;
        e.projRange = range;
        projectilesSeen += 1;
        nextHostSendAt = 0;
    }

    public function OnEnemyMove(task : CBTTaskPlayAnimationEventDecorator, animInfo : SAnimationEventAnimInfo)
    {
        var e : r_CoopHostEnemy;
        var npc : CNewNPC;
        var anim : name;
        var t : float;

        npc = task.GetNPC();
        anim = GetAnimNameFromEventAnimInfo(animInfo);
        if(!IsNameValid(anim))
        {
            return;
        }
        t = GetLocalAnimTimeFromEventAnimInfo(animInfo);
        if(!wasHost)
        {
            OnPuppetMoveAnim(npc, anim, CoopMoveKind(task, anim), t);
            return;
        }
        e = FindHostEnemyByNpc(npc);
        if(!e)
        {
            return;
        }
        if(anim == e.moveAnim && t >= e.moveAnimTime)
        {
            e.moveAnimTime = t;
            return;
        }
        e.moveSeq += 1;
        e.moveAnim = anim;
        e.moveAnimTime = t;
        e.moveStartTime = t;
        e.moveNamedAt = WO_Now();
        e.moveKind = CoopMoveKind(task, anim);
        e.moveParam = CoopMoveParam(task);
        lastMoveTask = task.ToString();
        // a dodge or taunt is made facing its target
        if(UserOf(npc.GetTarget()) != "")
        {
            e.attackTarget = UserOf(npc.GetTarget());
        }
        movesSeen += 1;
        lastMoveAnim = anim;
        lastMoveKind = e.moveKind;
        LogSync("LMV", e.netId, e.moveSeq, e.moveKind + "/" + NameToString(anim));
        // right now, not on the next frame's tick
        HostSend();
        nextHostSendAt = WO_Now() + HostInterval();
    }

    // member: a move animation started on a puppet (a new one or a restart): the mirrored move it was to make, or
    // one of its own
    private function OnPuppetMoveAnim(npc : CNewNPC, anim : name, kind : string, t : float)
    {
        var p : r_CoopPuppet;

        moveAnimEvents += 1;
        p = FindPuppetByNpc(npc);
        if(!p)
        {
            return;
        }
        if(anim == p.moveAnimSeen && t >= p.moveAnimSeenTime)
        {
            p.moveAnimSeenTime = t;
            return;
        }
        p.moveAnimSeen = anim;
        p.moveAnimSeenTime = t;
        lastPuppetMoveAnim = anim;
        if(kind == "")
        {
            return;
        }
        if(p.moveKind == kind && !p.moveStarted && WO_Now() < p.moveUntil)
        {
            MoveStarted(p);
        }
        else if(!(p.moveKind == kind && p.moveStarted))
        {
            puppetOwnMoves += 1;
            AddTrace("own " + NameToString(anim));
            return;
        }
        if(p.moveAnimAt < 0)
        {
            p.moveAnimAt = WO_Now() - p.movePlayedAt;
            p.moveAnimName = anim;
            LogSync("MM", p.netId, p.moveSeq, NameToString(anim));
        }
        if(!p.moveAnimated)
        {
            p.moveAnimated = true;
            puppetMovesAnimated += 1;
            if(kind == "dodge")
            {
                puppetDodgesAnimated += 1;
            }
        }
    }

    // diagnostics: one entry per mirrored move once it is over (warnings sent, accepted by its CBTTaskDodge, when that
    // task activated and with what, its first animation), the newest last
    private function TraceMove(p : r_CoopPuppet, outcome : string)
    {
        var line : string;

        if(p.moveKind == "")
        {
            return;
        }
        line = p.moveKind + " " + outcome + " sig=" + p.moveSignals + " acc=" + p.moveAccepted + " retgt=" + p.moveRetargets;
        if(p.moveKind == "parry")
        {
            line += " guarded=" + p.npc.IsGuarded() + " attacking=" + p.npc.IsAttacking() + " sinceAttack="
                + FloatToStringPrec(p.movePlayedAt - p.attackPlayedAt, 1);
        }
        if(p.moveActivatedAt >= 0)
        {
            line += " act=+" + FloatToStringPrec(p.moveActivatedAt, 2) + "/" + p.moveActStatus;
        }
        if(p.moveAnimAt >= 0)
        {
            line += " anim=" + NameToString(p.moveAnimName) + "@+" + FloatToStringPrec(p.moveAnimAt, 2);
        }
        AddTrace(line);
    }

    private function AddTrace(line : string)
    {
        moveTrace += " [" + line + "]";
        if(StrLen(moveTrace) > 1500)
        {
            moveTrace = StrRight(moveTrace, 1200);
        }
    }

    // the puppet's CBTTaskDodge accepted a warning (activated false) or activated, returning `status`
    public function NotePuppetDodge(npc : CNewNPC, activated : bool, status : EBTNodeStatus)
    {
        var p : r_CoopPuppet;

        p = FindPuppetByNpc(npc);
        if(!p || p.moveKind == "")
        {
            return;
        }
        if(!activated)
        {
            p.moveAccepted += 1;
            return;
        }
        // the latest activation; the move lasts until its animation can be over
        p.moveActivatedAt = WO_Now() - p.movePlayedAt;
        p.moveActStatus = "" + (int)status;
        p.moveUntil = MaxF(p.moveUntil, WO_Now() + 1.5);
        p.reactUntil = MaxF(p.reactUntil, p.moveUntil);
        p.slotAnimAt = WO_Now();
    }

    // the idle tree stays off until the move is over (a taunt takes longer)
    private function MoveStarted(p : r_CoopPuppet)
    {
        p.moveStarted = true;
        // its locomotion would take the leader's monster's dodge for a run and break the move off
        p.slotAnimAt = WO_Now();
        if(p.moveKind == "taunt")
        {
            p.moveUntil = MaxF(p.moveUntil, WO_Now() + 3.0);
        }
        else
        {
            p.moveUntil = MaxF(p.moveUntil, WO_Now() + 1.2);
        }
        p.reactUntil = MaxF(p.reactUntil, p.moveUntil);
        puppetMovesStarted += 1;
        if(p.moveKind == "taunt")
        {
            puppetTauntsStarted += 1;
        }
        else if(p.moveKind == "parry")
        {
            puppetParriesStarted += 1;
        }
    }

    // A shared monster took damage here: members replay the hit reaction on its puppet (the hitter's own game
    // already played it).
    public function OnEnemyDamaged(npc : CNewNPC, action : W3DamageAction)
    {
        var e : r_CoopHostEnemy;
        var attacker : CActor;

        if(!wasHost || !action.DealsAnyDamage() || action.IsDoTDamage())
        {
            return;
        }
        e = FindHostEnemyByNpc(npc);
        if(!e)
        {
            return;
        }

        attacker = (CActor)action.attacker;
        e.hitBy = "";
        if(attacker == thePlayer)
        {
            e.hitBy = theGame.r_getMultiplayerClient().getUsername();
        }
        else if(attacker && attacker.HasTag('MPEntity'))
        {
            e.hitBy = GhostOwner(attacker);
        }
        e.hitSeq += 1;
        e.lastHitAt = WO_Now();
        e.hitReaction = (int)action.GetHitReactionType();
        LogSync("LH", e.netId, e.attackSeq, IntToString(e.hitReaction));
        nextHostSendAt = 0;
    }

    // a line in the sync log from elsewhere in the mod (remotePlayer.ws)
    public function LogNote(kind : string, text : string)
    {
        LogSync(kind, 0, 0, CoopEncode(text));
    }

    // another player's character is playing the gesture of a sign they cast (remotePlayer.ws)
    public function NoteSignGesture(anim : string)
    {
        signGestures += 1;
        LogSync("SGP", 0, 0, CoopEncode(anim));
    }

    public function PendingHurtCount() : int
    {
        return hurts.Size();
    }

    // ------------------------------------------------------- the player menu's entries
    //
    // Witcher Online builds its radial menus out of items of its own (wo_joinParty and the rest), defined in its
    // DLC's XML. Remastered never registers those definitions, so the adds do nothing and the menu draws empty.
    // Instead every entry now rides on a plain game item that does exist, and the label and icon it should show
    // are kept here, by the item's flash id, for the grid override in anno.ws and the click in OnCallSelectItem.

    private var menuCarrier : int;     // the carrier name to try first for the next entry
    private var menuInvs : array<CInventoryComponent>;
    private var menuIds : array<int>;
    private var menuActions : array<name>;
    private var menuLabels : array<string>;
    private var menuIcons : array<string>;

    public function MenuClear()
    {
        menuInvs.Clear();
        menuIds.Clear();
        menuActions.Clear();
        menuLabels.Clear();
        menuIcons.Clear();
        menuEntries = 0;
        menuCarrier = 0;
    }

    // Plain game items that exist in every install, do not stack (so each add is a grid slot of its own) and are
    // never seen as themselves: the label and icon drawn over them come from MenuAdd.
    private function MenuCarrierName(i : int) : name
    {
        if(i == 1)
        {
            return 'Illusion Medallion';
        }
        if(i == 2)
        {
            return 'q103_bell';
        }
        if(i == 3)
        {
            return 'q203_eyeofloki';
        }
        if(i == 4)
        {
            return 'Potestaquisitor';
        }
        if(i == 5)
        {
            return 'ciris_phylactery';
        }
        if(i == 6)
        {
            return 'q403_ciri_meteor';
        }
        return 'Oil Lamp';
    }

    // One entry: adds the carrier item to the menu's own inventory and remembers what it stands for. The carrier
    // is a plain game item that does not stack, so each add is a grid slot of its own.
    public function MenuAdd(inv : CInventoryComponent, action : name, label : string, icon : string) : bool
    {
        var ids : array<SItemUniqueId>;
        var id, attempt, which : int;
        var got : bool;

        if(!inv)
        {
            return false;
        }
        for(attempt = 0; attempt < 7; attempt += 1)
        {
            which = menuCarrier + attempt;
            if(which >= 7)
            {
                which -= 7;
            }
            ids.Clear();
            ids = inv.AddAnItem(MenuCarrierName(which), 1, true, true);
            if(ids.Size() > 0)
            {
                id = ItemToFlashUInt(ids[0]);
                if(MenuIndex(inv, id) < 0)
                {
                    menuCarrier = which;  // this one makes a slot of its own, so start with it next time
                    got = true;
                    break;
                }
                // it stacked onto an entry already there: try the next carrier
            }
        }
        if(!got)
        {
            return false;
        }
        menuInvs.PushBack(inv);
        menuIds.PushBack(id);
        menuActions.PushBack(action);
        menuLabels.PushBack(label);
        menuIcons.PushBack(icon);
        menuEntries += 1;
        return true;
    }

    private function MenuIndex(inv : CInventoryComponent, id : int) : int
    {
        var i : int;

        for(i = 0; i < menuIds.Size(); i += 1)
        {
            if(menuIds[i] == id)
            {
                if(menuInvs[i] == inv)
                {
                    return i;
                }
            }
        }
        return -1;
    }

    // What the menu entry stands for: the wo_* name Witcher Online's own handler expects, or '' for an item that
    // is not an entry of ours (every other inventory grid in the game goes through the same override)
    public function MenuAction(inv : CInventoryComponent, item : SItemUniqueId) : name
    {
        var i : int;

        i = MenuIndex(inv, ItemToFlashUInt(item));
        if(i < 0)
        {
            return '';
        }
        return menuActions[i];
    }

    public function MenuLabel(inv : CInventoryComponent, item : SItemUniqueId) : string
    {
        var i : int;

        i = MenuIndex(inv, ItemToFlashUInt(item));
        if(i < 0)
        {
            return "";
        }
        return menuLabels[i];
    }

    // The name a menu click stands for: the entry's wo_* name, or the item's own for anything not ours
    public function MenuNameOf(inv : CInventoryComponent, item : SItemUniqueId) : name
    {
        var n : name;

        n = MenuAction(inv, item);
        if(n == '')
        {
            if(inv)
            {
                n = inv.GetItemName(item);
            }
        }
        return n;
    }

    public function MenuIcon(inv : CInventoryComponent, item : SItemUniqueId) : string
    {
        var i : int;

        i = MenuIndex(inv, ItemToFlashUInt(item));
        if(i < 0)
        {
            return "";
        }
        return menuIcons[i];
    }

    // "np epoch tick count {name x y z}": the people a party member standing here could talk to - whoever has
    // something to say (an interaction scene) or sells things within 30 m of their character. Its game answers by
    // naming the ones its own world does not have.
    private function SendNearPeople(now : float)
    {
        var client : r_MultiplayerClient;
        var globals : array<r_RemotePlayer>;
        var entities : array<CGameplayEntity>;
        var people : array<CActor>;
        var actor : CActor;
        var pos : Vector;
        var text, me : string;
        var area : int;
        var i, j : int;

        if(now - lastPeopleSend < 2.0)
        {
            return;
        }
        lastPeopleSend = now;
        client = theGame.r_getMultiplayerClient();
        me = client.getUsername();
        area = WO_CurrentAreaCode();
        globals = client.getGlobalPlayers();
        for(i = 0; i < globals.Size(); i += 1)
        {
            if(!globals[i] || !globals[i].inParty || globals[i].joinedParty != me || globals[i].area != area
                || VecDistance(globals[i].pos, thePlayer.GetWorldPosition()) > COOP_SHARE_RANGE())
            {
                continue;
            }
            entities.Clear();
            FindGameplayEntitiesInSphere(entities, globals[i].pos, 30, 48, '', FLAG_OnlyAliveActors + FLAG_ExcludePlayer);
            for(j = 0; j < entities.Size(); j += 1)
            {
                actor = (CActor)entities[j];
                if(!IsSomeoneToTalkTo(actor))
                {
                    continue;
                }
                if(!people.Contains(actor))
                {
                    people.PushBack(actor);
                }
            }
        }
        if(people.Size() == 0 && peopleShared == 0)
        {
            return;
        }
        if(people.Size() > 12)
        {
            people.Resize(12);
        }
        peopleShared = people.Size();
        peopleTick += 1;
        text = "coop np " + epoch + " " + peopleTick + " " + people.Size();
        for(i = 0; i < people.Size(); i += 1)
        {
            pos = people[i].GetWorldPosition();
            text += " " + CoopEncode(people[i].GetReadableName()) + " " + FloatToStringPrec(pos.X, 1)
                + " " + FloatToStringPrec(pos.Y, 1) + " " + FloatToStringPrec(pos.Z, 1);
        }
        WO_Send(text);
    }

    // A monster that came apart here: the engine picks one of its template's wounds and the dismemberment
    // component shows it. A member's copy dies by script and shows none, so the name is read here and sent on.
    // A wound only ever appears in a hit or a death animation, so nothing is read while the monster is up and
    // unhurt.
    // Whether any party member's character is within `range` of there.
    private function NearAnyMember(pos : Vector, range : float) : bool
    {
        var players : array<r_RemotePlayer>;
        var i : int;

        players = theGame.r_getMultiplayerClient().getPlayers();
        for(i = 0; i < players.Size(); i += 1)
        {
            if(players[i] && players[i].ghost && IsMyPartyMember(players[i].username)
                && VecDistance(players[i].ghost.GetWorldPosition(), pos) < range)
            {
                return true;
            }
        }
        return false;
    }

    private function WatchWound(e : r_CoopHostEnemy, now : float)
    {
        var dc : CDismembermentComponent;
        var w : name;

        if(e.wound != '' || !e.npc)
        {
            return;
        }
        if(e.deadAt < 0 && now - e.lastHitAt > 2.0)
        {
            return;
        }
        dc = (CDismembermentComponent)e.npc.GetComponentByClassName('CDismembermentComponent');
        if(!dc)
        {
            return;
        }
        w = dc.GetVisibleWoundName();
        if(w == '')
        {
            return;
        }
        e.wound = w;
        e.woundSends = 0;
        woundsSeen += 1;
        LogSync("DM", e.netId, 0, NameToString(w));
    }

    public var lateBodyForTest : float;   // seconds a body takes to settle, for a slope the tests do not have

    private function WatchDrop(e : r_CoopHostEnemy, now : float)
    {
        var d : r_CoopDrop;

        if(GetRole() != 1)
        {
            return;
        }
        d = new r_CoopDrop in this;
        d.netId = e.netId;
        d.npc = e.npc;
        d.deadAt = now;
        d.spot = e.npc.GetWorldPosition();
        drops.PushBack(d);
    }

    // The body in this world is lootable; the copy in a member's is not, because dropping loot is the work of the
    // death behaviour tree and a copy has no AI of its own. So the items are read off this world's body and sent,
    // and the member fills its copy's. The engine takes a moment over it (longer for a body that rolls down a slope),
    // so each death is given twelve seconds before it is called empty-handed.
    // "lt epoch netId count {item quantity}"
    // "dm epoch tick count {netId wound}": what the leader's monsters came apart with. Sent for 30 ticks after
    // a wound appears, so a member that missed a packet still hears it; nothing goes out while there are none.
    // A member asks how long the trip takes: the stamp is its own clock (ms since its first ping), so only this
    // game ever reads it and no clocks have to agree. "pg epoch stamp", twice a second.
    private function SendPing(now : float)
    {
        if(GetRole() == 0)
        {
            return;
        }
        if(pingBase == 0)
        {
            pingBase = now;
        }
        if(!DueNow(now, nextPingAt, 0.5))
        {
            return;
        }
        WO_Send("coop pg " + epoch + " " + (int)((now - pingBase) * 1000.0));
    }

    private function OnPing(sender : string, count : int)
    {
        var i : int;

        if(GetRole() == 0 || count < 3 || !SharesMyParty(sender))
        {
            return;
        }
        for(i = 0; i < pingUsers.Size(); i += 1)
        {
            if(pingUsers[i] == sender)
            {
                if(pingStamps[i] != StringToInt(WO_Str(2), 0))
                {
                    pingStamps[i] = StringToInt(WO_Str(2), 0);
                    pingEchoDue = true;
                }
                return;
            }
        }
        pingUsers.PushBack(sender);
        pingStamps.PushBack(StringToInt(WO_Str(2), 0));
        pingEchoDue = true;
    }

    // The leader hands every member's last stamp back, all in one line: "pr epoch count {user stamp}".
    private function SendPingEcho()
    {
        var line : string;
        var i : int;

        if(!pingEchoDue || pingUsers.Size() < 1)
        {
            return;   // nothing new to hand back (and an unchanged line would go nowhere anyway)
        }
        pingEchoDue = false;
        for(i = pingUsers.Size() - 1; i >= 0; i -= 1)
        {
            if(!SharesMyParty(pingUsers[i]))
            {
                pingUsers.Erase(i);   // gone: it needs no answer
                pingStamps.Erase(i);
            }
        }
        for(i = 0; i < pingUsers.Size(); i += 1)
        {
            line += " " + CoopEncode(pingUsers[i]) + " " + pingStamps[i];
        }
        WO_Send("coop pr " + epoch + " " + pingUsers.Size() + line);
    }

    private function OnPingEcho(sender : string, count : int)
    {
        var rtt, now : float;
        var n, i, idx : int;

        if(GetRole() == 0 || count < 4 || pingBase == 0 || !SharesMyParty(sender))
        {
            return;
        }
        now = WO_Now();
        n = StringToInt(WO_Str(2), 0);
        idx = 3;
        for(i = 0; i < n && idx + 1 < count; i += 1)
        {
            if(CoopDecode(WO_Str(idx)) == theGame.r_getMultiplayerClient().getUsername())
            {
                rtt = (now - pingBase) - ((float)StringToInt(WO_Str(idx + 1), 0)) / 1000.0;
                // an echo of a stamp already answered comes back again (the channel repeats): only a fresh,
                // sane measurement counts
                if(rtt > 0.001 && rtt < 2.0)
                {
                    pingsHeard += 1;
                    NoteRtt(sender, rtt);
                    if(sender == leaderName)
                    {
                        // the one the lead is built on
                        linkRtt = linkRtt <= 0 ? rtt : linkRtt * 0.7 + rtt * 0.3;
                    }
                }
                return;
            }
            idx += 2;
        }
    }

    // The leader's members, and a member's leader: everyone this game shares a party with.
    private function SharesMyParty(user : string) : bool
    {
        return user == leaderName || IsMyPartyMember(user);
    }

    private function NoteRtt(user : string, rtt : float)
    {
        var i : int;

        for(i = 0; i < rttUsers.Size(); i += 1)
        {
            if(rttUsers[i] == user)
            {
                rttValues[i] = rttValues[i] * 0.7 + rtt * 0.3;
                return;
            }
        }
        rttUsers.PushBack(user);
        rttValues.PushBack(rtt);
    }

    // The round trip to that player in milliseconds, 0 when it has not been measured (the party HUD shows it).
    public function RttMsTo(user : string) : int
    {
        var i : int;

        for(i = 0; i < rttUsers.Size(); i += 1)
        {
            if(rttUsers[i] == user)
            {
                return (int)(rttValues[i] * 1000.0);
            }
        }
        return 0;
    }

    private function SendWounds()
    {
        var e : r_CoopHostEnemy;
        var line : string;
        var n, i : int;

        for(i = 0; i < hostEnemies.Size() && n < 12; i += 1)
        {
            e = hostEnemies[i];
            if(e.wound != '' && e.woundSends < 30)
            {
                e.woundSends += 1;
                line += " " + e.netId + " " + NameToString(e.wound);
                n += 1;
            }
        }
        if(n < 1)
        {
            return;
        }
        woundTick += 1;
        woundsSent += 1;
        WO_Send("coop dm " + epoch + " " + woundTick + " " + n + line);
    }

    private function SendDrops(now : float)
    {
        var remains : W3ActorRemains;
        var inv : CInventoryComponent;
        var ids : array<SItemUniqueId>;
        var items : string;
        var d : r_CoopDrop;
        var sent : int;
        var i, j : int;

        for(i = drops.Size() - 1; i >= 0; i -= 1)
        {
            d = drops[i];
            if(now - d.deadAt < lateBodyForTest)
            {
                continue;
            }
            remains = RemainsOf(d);
            if(!remains && now - d.deadAt < 12.0)
            {
                continue;   // the body is not done falling over
            }
            sent = 0;
            items = "";
            lastDropNames = "|";
            inv = NULL;
            if(remains)
            {
                inv = (CInventoryComponent)remains.GetComponentByClassName('CInventoryComponent');
            }
            if(inv)
            {
                ids.Clear();
                inv.GetAllItems(ids);
                for(j = 0; j < ids.Size(); j += 1)
                {
                    if(sent >= 12)
                    {
                        break;
                    }
                    items += " " + CoopEncode(NameToString(inv.GetItemName(ids[j]))) + " " + inv.GetItemQuantity(ids[j]);
                    lastDropNames += NameToString(inv.GetItemName(ids[j])) + "|";
                    sent += 1;
                }
            }
            WO_Send("coop lt " + epoch + " " + d.netId + " " + sent + items);
            dropsSent += 1;
            dropItemsSent += sent;
            lastDrop = IntToString(d.netId) + ":" + sent;
            LogSync("LT", d.netId, sent, "");
            drops.Erase(i);
        }
    }

    // the body this death left, if any: the remains the engine made for it, or any lying where it fell
    private function RemainsOf(d : r_CoopDrop) : W3ActorRemains
    {
        var entities : array<CGameplayEntity>;
        var remains : W3ActorRemains;
        var spot : Vector;
        var i : int;

        spot = d.spot;
        if(d.npc)
        {
            spot = d.npc.GetWorldPosition();
        }
        FindGameplayEntitiesInSphere(entities, spot, 5.0, 24, '', FLAG_ExcludePlayer);
        for(i = 0; i < entities.Size(); i += 1)
        {
            remains = (W3ActorRemains)entities[i];
            if(remains)
            {
                if(!d.npc || !remains.GetOwner() || remains.GetOwner() == d.npc)
                {
                    return remains;
                }
            }
        }
        return NULL;
    }

    // Someone a player would walk up to: a character this world placed for its own reasons, not one of the
    // crowd walking past, not a monster (those are shared as copies), not another player. Remastered answers
    // GetReadableName with the entity template's path, which is what tells them apart.
    // Whether this person is on their feet, from how far the head is above them: about 1.6 m standing, and under
    // half of that asleep or sitting. The figures stood in a member's world have no pose of their own, so one of
    // these would stand where its original lies - which is what a player met, and read as a bug.
    private function StandsUpright(npc : CNewNPC) : bool
    {
        return UprightBy(npc) > 1.0;
    }

    // how far the head is above the feet: a body on the ground keeps its head within a few tens of centimetres
    private function UprightBy(npc : CNewNPC) : float
    {
        var head, feet : Vector;

        head = CoopBoneSpot(npc, 'head');
        feet = npc.GetWorldPosition();
        return head.Z - feet.Z;
    }

    // what this world makes of a body, for the log when one will not go down
    private function BodyState(npc : CNewNPC) : string
    {
        var mpac : CMovingPhysicalAgentComponent;

        mpac = (CMovingPhysicalAgentComponent)npc.GetMovingAgentComponent();
        return "up=" + FloatToStringPrec(UprightBy(npc), 2) + " alive=" + npc.IsAlive()
            + " isDead=" + npc.isDead + " ragdolled=" + npc.IsRagdolled()
            + " hasRagdoll=" + (mpac && mpac.HasRagdoll()) + " deathAnim=" + npc.ShouldPlayDeathAnim()
            + " weight=" + FloatToStringPrec(npc.GetBehaviorVariable('Ragdoll_Weight'), 1)
            + " agony=" + npc.IsInAgony();
    }

    private function IsSomeoneToTalkTo(actor : CActor) : bool
    {
        var npc : CNewNPC;
        var path : string;

        npc = (CNewNPC)actor;
        if(!npc || npc.HasTag('MPEntity') || npc.IsHorse() || IsPuppet(npc) || npc.IsMonster())
        {
            return false;
        }
        if(npc.HasTag('W3CoopMirror'))
        {
            return false;
        }
        path = npc.GetReadableName();
        if(path == "")
        {
            return false;
        }
        if(StrFindFirst(path, "community_npcs") >= 0 || StrFindFirst(path, "crowd_npc") >= 0)
        {
            return false;
        }
        if(!StandsUpright(npc))
        {
            return false;   // asleep, sitting, on the ground: a figure stood here would be stood wrongly
        }
        return StrFindFirst(path, "dlc_mpmod") < 0;
    }

    // "...\main_npc\hattori.w2ent" -> "hattori": what to call them on screen
    private function PersonLabel(path : string) : string
    {
        var work, left, right, ch, tail : string;
        var i : int;

        work = path;
        if(StrSplitLast(work, ".", left, right))
        {
            work = left;
        }
        for(i = StrLen(work) - 1; i >= 0; i -= 1)
        {
            ch = StrMid(work, i, 1);
            if(StrFindFirst("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_", ch) < 0)
            {
                break;
            }
            tail = ch + tail;
        }
        if(tail == "")
        {
            return path;
        }
        return tail;
    }

    // The member's side: the list is only written down here. Asking the world who stands nearby from inside the
    // message pump faults the game, so the comparison waits for this game's own tick (CheckMissingPeople).
    private function OnNearPeople(sender : string, count : int)
    {
        var spot : Vector;
        var who : string;
        var n, i, idx : int;

        if(GetRole() != 2 || sender != leaderName || count < 4)
        {
            return;
        }
        peopleHeard += 1;
        peopleHeardAt = WO_Now();
        n = StringToInt(WO_Str(3), 0);
        heardPeople.Clear();
        heardSpots.Clear();
        idx = 4;
        for(i = 0; i < n; i += 1)
        {
            if(idx + 3 >= count)
            {
                break;
            }
            who = WO_Str(idx);
            spot.X = StringToFloat(WO_Str(idx + 1), 0);
            spot.Y = StringToFloat(WO_Str(idx + 2), 0);
            spot.Z = StringToFloat(WO_Str(idx + 3), 0);
            heardPeople.PushBack(who);
            heardSpots.PushBack(spot);
            idx += 4;
        }
        peopleListed = n;
        peopleDue = true;
    }

    // The wounds the leader's monsters came apart with, for their copies here: a copy is the same monster
    // template, so the wound chosen there is defined here as well (IsWoundDefined says so). A copy still on its
    // feet keeps the wound until it dies, which is when the engine's own death path would have applied one.
    private function OnWounds(sender : string, count : int)
    {
        var p : r_CoopPuppet;
        var w : name;
        var n, i, idx : int;

        if(GetRole() != 2 || sender != leaderName || leaderEpoch == 0 || count < 6
            || StringToInt(WO_Str(1), 0) != leaderEpoch)
        {
            return;
        }
        n = StringToInt(WO_Str(3), 0);
        idx = 4;
        for(i = 0; i < n && idx + 1 < count; i += 1)
        {
            p = FindPuppet(StringToInt(WO_Str(idx), 0));
            w = WO_ToName(WO_Str(idx + 1));
            if(p && p.npc && !p.woundApplied && p.wound != w)
            {
                p.wound = w;
                p.woundAt = WO_Now();
                if(!p.alive)
                {
                    FireWound(p);
                }
            }
            idx += 2;
        }
    }

    // The game's own order: the wound and the direction it flies in, the behaviour variable that picks the death
    // animation, then the component shows it a frame later (DelayedDismemberTimer, which drops its gear as well).
    private function FireWound(p : r_CoopPuppet)
    {
        if(p.woundApplied || p.wound == '' || !p.npc)
        {
            return;
        }
        p.woundApplied = true;
        if(!p.npc.IsWoundDefined(p.wound))
        {
            woundsUnknown += 1;
            return;
        }
        p.npc.SetDismembermentInfo(p.wound, p.npc.GetWorldPosition() - thePlayer.GetWorldPosition(), false);
        p.npc.AddTimer('DelayedDismemberTimer', 0.05);
        p.npc.SetBehaviorVariable('dismemberAnim', 1.0);
        // which limb went: the graph picks the death animation from this, and a body that came apart without it
        // had none to play and kept its feet
        p.npc.SetBehaviorVariable('FinisherDeathType', (int)DeathTypeOfWound(p.npc, p.wound));
        woundsApplied += 1;
        LogSync("DA", p.netId, 0, NameToString(p.wound));
    }

    // the game's own reading of a wound (ProcessDismembermentDeathAnim): which limb went
    private function DeathTypeOfWound(npc : CNewNPC, wound : name) : EFinisherDeathType
    {
        var dc : CDismembermentComponent;
        var curve : name;

        dc = (CDismembermentComponent)npc.GetComponentByClassName('CDismembermentComponent');
        if(!dc)
        {
            return EFDT_None;
        }
        curve = dc.GetMainCurveName(wound);
        if(curve == 'head')
        {
            npc.SoundEvent("grunt_vo_death_stop", 'head');
            return EFDT_Head;
        }
        if(curve == 'torso' || curve == 'torso_left' || curve == 'torso_right')
        {
            return EFDT_Torso;
        }
        if(curve == 'arm_left')
        {
            return EFDT_ArmLeft;
        }
        if(curve == 'arm_right')
        {
            return EFDT_ArmRight;
        }
        if(curve == 'leg_left')
        {
            return EFDT_LegLeft;
        }
        if(curve == 'leg_right')
        {
            return EFDT_LegRight;
        }
        return EFDT_None;
    }

    private function OnDrop(sender : string, count : int)
    {
        var d : r_CoopDropHere;
        var dropEpoch, netId, n, i, idx : int;

        if(GetRole() != 2 || sender != leaderName || count < 4)
        {
            return;
        }
        dropEpoch = StringToInt(WO_Str(1), 0);
        netId = StringToInt(WO_Str(2), 0);
        n = StringToInt(WO_Str(3), 0);
        if(dropEpoch == 0 || netId <= 0 || n < 0 || n > (count - 4) / 2)
        {
            return;
        }
        dropsHeard += 1;
        d = new r_CoopDropHere in this;
        d.leader = sender;
        d.epoch = dropEpoch;
        d.netId = netId;
        d.heardAt = WO_Now();
        idx = 4;
        for(i = 0; i < n; i += 1)
        {
            if(idx + 1 >= count)
            {
                break;
            }
            d.items.PushBack(WO_ToName(CoopDecode(WO_Str(idx))));
            d.counts.PushBack(StringToInt(WO_Str(idx + 1), 1));
            idx += 2;
        }
        dropsHere.PushBack(d);
    }

    // What the leader's monster dropped, put on the body of its copy here, so a member who killed it has
    // something to loot. Waits for the copy to be dead and for its body to still be here; given up on after
    // fifteen seconds (the copy may have been let go of, or never arrived). The leader stops naming a dead monster after
    // about 2 s, and its body can take longer to settle, so the copies that died are remembered here.
    private function GiveDrops(now : float)
    {
        var d : r_CoopDropHere;
        var body : CNewNPC;
        var i : int;

        RememberFallen(now);
        for(i = dropsHere.Size() - 1; i >= 0; i -= 1)
        {
            d = dropsHere[i];
            if(d.leader != leaderName)
            {
                dropsHere.Erase(i);
                continue;
            }
            // The loot list may reach us before the snapshot that introduces this epoch.
            if(leaderEpoch == 0 || d.epoch != leaderEpoch)
            {
                if(now - d.heardAt > 15.0)
                {
                    dropsHere.Erase(i);
                }
                continue;
            }
            body = FallenByNetId(d.netId);
            if(body)
            {
                GiveDropTo(body, d);
                dropsHere.Erase(i);
                continue;
            }
            if(now - d.heardAt > 15.0)
            {
                dropsHere.Erase(i);
            }
        }
    }

    private function RememberFallen(now : float)
    {
        var b : r_CoopBody;
        var i : int;

        for(i = fallen.Size() - 1; i >= 0; i -= 1)
        {
            if(!fallen[i].npc || now - fallen[i].killedAt > 60.0)
            {
                fallen.Erase(i);
            }
        }
        for(i = 0; i < puppets.Size(); i += 1)
        {
            if(puppets[i].npc && !puppets[i].alive && !puppets[i].npc.IsAlive() && !FallenByNetId(puppets[i].netId))
            {
                b = new r_CoopBody in this;
                b.npc = puppets[i].npc;
                b.netId = puppets[i].netId;
                b.killedAt = now;
                fallen.PushBack(b);
            }
        }
    }

    private function FallenByNetId(netId : int) : CNewNPC
    {
        var i : int;

        for(i = 0; i < fallen.Size(); i += 1)
        {
            if(fallen[i].netId == netId)
            {
                return fallen[i].npc;
            }
        }
        return NULL;
    }

    private function GiveDropTo(fallenNpc : CNewNPC, d : r_CoopDropHere)
    {
        var inv : CInventoryComponent;
        var remains : W3ActorRemains;
        var body : CEntity;
        var given : int;
        var i : int;

        dropsGiven += 1;
        lastDropNames = "|";
        for(i = 0; i < d.items.Size(); i += 1)
        {
            lastDropNames += NameToString(d.items[i]) + "|";
        }
        if(d.items.Size() == 0)
        {
            return;   // its own body held nothing either
        }
        inv = fallenNpc.GetInventory();
        if(!inv)
        {
            return;
        }
        for(i = 0; i < d.items.Size(); i += 1)
        {
            inv.AddAnItem(d.items[i], Max(d.counts[i], 1), true, true);
            given += 1;
        }
        // the same call the death behaviour tree makes, which a copy never runs
        body = inv.ThrowAwayLootableItems(true);
        remains = (W3ActorRemains)body;
        if(remains)
        {
            remains.LootDropped(fallenNpc);
        }
        dropItemsGiven += given;
        lastDrop = IntToString(d.netId) + ":" + given;
        LogSync("LG", d.netId, given, "");
    }

    public function PuppetByNetId(netId : int) : r_CoopPuppet
    {
        var i : int;

        for(i = 0; i < puppets.Size(); i += 1)
        {
            if(puppets[i].netId == netId)
            {
                return puppets[i];
            }
        }
        return NULL;
    }

    // Who of the people the leader listed this world does not have. The label is the last part of the template
    // path, because that is what a player would say to their friend ("the armourer isn't here").
    private function CheckMissingPeople()
    {
        var here : array<CActor>;
        var missingNow : array<string>;
        var missing : string;
        var i, j, gone : int;
        var found : bool;

        if(!peopleDue)
        {
            return;
        }
        peopleDue = false;
        here = thePlayer.GetNPCsAndPlayersInRange(50, 48, '', FLAG_OnlyAliveActors + FLAG_ExcludePlayer);
        for(i = 0; i < heardPeople.Size(); i += 1)
        {
            if(VecDistance(heardSpots[i], thePlayer.GetWorldPosition()) > 40)
            {
                continue;  // too far from this player to judge
            }
            found = false;
            for(j = 0; j < here.Size(); j += 1)
            {
                if(here[j])
                {
                    if(!here[j].HasTag('W3CoopMirror'))
                    {
                        if(CoopEncode(here[j].GetReadableName()) == heardPeople[i])
                        {
                            found = true;
                            break;
                        }
                    }
                }
            }
            if(!found)
            {
                StandSomeoneHere(heardPeople[i], heardSpots[i]);
                missingNow.PushBack(heardPeople[i]);
            }
            if(!found)
            {
                gone += 1;
                if(gone <= 3)
                {
                    if(missing != "")
                    {
                        missing += ", ";
                    }
                    missing += PersonLabel(CoopDecode(heardPeople[i]));
                }
            }
        }
        peopleMissing = gone;
        peopleMissingNames = missing;
        SendOthersAway(missingNow);
        LogSync("NP", gone, heardPeople.Size(), CoopEncode(missing));
        TellAboutMissingPeople(gone, missing);
    }

    // One of the leader's people, standing here as a sight: out of gameplay (nothing targets it, it takes no
    // hits, it cannot be talked to) and gone again as soon as the leader stops listing it.
    private function StandSomeoneHere(who : string, spot : Vector)
    {
        var template : CEntityTemplate;
        var npc : CNewNPC;
        var ent : CEntity;
        var rot : EulerAngles;
        var path : string;

        if(mirrorNames.Contains(who) || mirrors.Size() >= 6)
        {
            return;
        }
        path = CoopDecode(who);
        template = (CEntityTemplate)LoadResource(path, true);
        if(!template)
        {
            return;   // this world does not have that character's template either
        }
        ent = theGame.CreateEntity(template, spot, rot, true, false, false, PM_DontPersist);
        npc = (CNewNPC)ent;
        if(!npc)
        {
            if(ent)
            {
                ent.Destroy();
            }
            return;
        }
        npc.AddTag('W3CoopMirror');
        npc.SetGameplayVisibility(false);
        npc.EnableCollisions(false);          // as Witcher Online's own player characters: never in the way
        npc.EnableCharacterCollisions(false);
        npc.SetCanPlayHitAnim(false);
        npc.SetImmortalityMode(AIM_Invulnerable, AIC_Default, true);
        npc.SetAttitude(thePlayer, AIA_Friendly);
        mirrorNames.PushBack(who);
        mirrors.PushBack(ent);
        peopleMirrored += 1;
        LogSync("NM", mirrors.Size(), 0, who);
    }

    // ...and the ones the leader no longer lists as missing go
    private function SendOthersAway(stillMissing : array<string>)
    {
        var i : int;

        for(i = mirrors.Size() - 1; i >= 0; i -= 1)
        {
            if(stillMissing.Contains(mirrorNames[i]))
            {
                continue;
            }
            if(mirrors[i])
            {
                mirrors[i].Destroy();
            }
            mirrors.Erase(i);
            mirrorNames.Erase(i);
        }
    }

    public function SendEveryoneAway()
    {
        var empty : array<string>;

        SendOthersAway(empty);
    }

    // said at most once a minute, and only when it changed: the worlds part where the two players' quests do
    private function TellAboutMissingPeople(gone : int, missing : string)
    {
        var now : float;

        now = WO_Now();
        if(gone < 1 || missing == peopleToldNames)
        {
            return;
        }
        if(now - peopleToldAt < 60)
        {
            return;
        }
        peopleToldAt = now;
        peopleToldNames = missing;
        if(gone == 1)
        {
            theGame.GetGuiManager().ShowNotification(leaderName + " can talk to someone who is not here: " + missing);
            return;
        }
        theGame.GetGuiManager().ShowNotification(leaderName + " can talk to " + gone + " people who are not here: " + missing);
    }

    // ---------------------------------------------------------------- member

    // inbound COOP message from the client's pump; fields are read with WO_Str
    public function OnMessage()
    {
        var client : r_MultiplayerClient;
        var sender : string;
        var count : int;

        client = theGame.r_getMultiplayerClient();
        sender = WO_Str(-1);
        count = StringToInt(WO_Str(-3), 0);
        if(!client || sender == client.getUsername() || count < 1)
        {
            return;
        }

        EnsureIds();
        if(WO_Str(0) == "en")
        {
            OnSnapshot(sender, count);
        }
        else if(WO_Str(0) == "hit")
        {
            OnHits(sender, count);
        }
        else if(WO_Str(0) == "hurt")
        {
            OnHurts(sender, count);
        }
        else if(WO_Str(0) == "jr")
        {
            OnJournal(sender, count);
        }
        else if(WO_Str(0) == "fx")
        {
            OnFacts(sender, count);
        }
        else if(WO_Str(0) == "sc")
        {
            OnScenePlay(sender, count);
        }
        else if(WO_Str(0) == "jn")
        {
            OnJournalSnapshot(sender, count);
        }
        else if(WO_Str(0) == "hz")
        {
            OnParkedHorse(sender);
        }
        else if(WO_Str(0) == "pt")
        {
            OnThrows(sender, count);
        }
        else if(WO_Str(0) == "np")
        {
            OnNearPeople(sender, count);
        }
        else if(WO_Str(0) == "lt")
        {
            OnDrop(sender, count);
        }
        else if(WO_Str(0) == "dm")
        {
            OnWounds(sender, count);
        }
        else if(WO_Str(0) == "pg")
        {
            OnPing(sender, count);
        }
        else if(WO_Str(0) == "pr")
        {
            OnPingEcho(sender, count);
        }
    }

    // This player's horse standing where it was left (not ridden, within 100 m): other players' games keep Witcher
    // Online's horse for this player there (by itself it showed that horse only while ridden). With it, this player's
    // own effects that show (OwnShownEffects), for their character in the others' games. "hz seq 1 x y z yaw effects",
    // or "hz seq 0 0 0 0 0 effects"; then the W3Coop version and this game's clock. Effects at once when they
    // changed, the horse within 0.3 s, else every 2 s (any
    // player, in a party or not). The count makes each one new: the client passes a channel's message on only when it
    // changed.
    private function SendParkedHorse(now : float)
    {
        var horse : CNewNPC;
        var pos : Vector;
        var text, effects, scene : string;

        horse = thePlayer.GetHorseWithInventory();
        text = "0 0 0 0 0";
        if(horse && !thePlayer.IsUsingHorse() && VecDistance(horse.GetWorldPosition(), thePlayer.GetWorldPosition()) < 100)
        {
            pos = horse.GetWorldPosition();
            text = "1 " + FloatToStringPrec(pos.X, 2) + " " + FloatToStringPrec(pos.Y, 2) + " " + FloatToStringPrec(pos.Z, 2)
                + " " + FloatToStringPrec(horse.GetHeading(), 1);
        }
        effects = OwnShownEffects();
        scene = "0";
        if(InSceneHere())
        {
            scene = "1";
        }
        if(InCutsceneHere())
        {
            scene = "3";   // one nobody can act in...
            if(cinematic)
            {
                scene = "2";   // ...and a film at that, as against a conversation
            }
        }
        if(muteHz)
        {
            return;
        }
        if((effects != ownShownText && now - parkedSentAt >= 0.1) || (text != parkedText && now - parkedSentAt >= 0.3)
            || scene != sentScene || now - parkedSentAt >= 2.0)
        {
            parkedText = text;
            ownShownText = effects;
            sentScene = scene;
            parkedSentAt = now;
            parkedSent += 1;
            WO_Send("coop hz " + parkedSent + " " + text + " " + effects + " " + OwnVersion() + " "
                + GameTimeToSeconds(theGame.GetGameTime()) + " " + scene);
        }
    }

    private var sentScene : string;
    private var cinematic : bool;
    public var cinematicsSeen : int;

    // the scene playing here went into a cutscene or a movie, or came out of one (anno.ws)
    public function OnCinematic(on : bool)
    {
        cinematic = on;
        if(on)
        {
            cinematicsSeen += 1;
        }
        SendSceneNow();
    }

    public function InCinematicHere() : bool
    {
        return cinematic;
    }

    // a scene this player cannot act in at all: a cutscene, and most conversations too
    private function InCutsceneHere() : bool
    {
        if(thePlayer.IsInNonGameplayCutscene())
        {
            return true;
        }
        if(theGame.IsCurrentlyPlayingNonGameplayScene())
        {
            return true;
        }
        return currentScene != "";
    }

    // this game is in a cutscene or a dialogue, so gameplay here is suspended (currentScene also carries the
    // scene the tests name)
    private function InSceneHere() : bool
    {
        if(theGame.IsDialogOrCutscenePlaying())
        {
            return true;
        }
        if(thePlayer.IsInNonGameplayCutscene())
        {
            return true;
        }
        return currentScene != "";
    }

    // Said at once when a scene starts or ends, because the game stops ticking this loop while one plays.
    private function SendSceneNow()
    {
        parkedSentAt = -999;
        SendParkedHorse(WO_Now());
    }

    // this player's effects that show (CoopShowsEffect), "type:seconds,..." or "-"
    private function OwnShownEffects() : string
    {
        var buffs : array<CBaseGameplayEffect>;
        var text, piece : string;
        var i : int;

        text = "";
        buffs = thePlayer.GetBuffs();
        for(i = 0; i < buffs.Size(); i += 1)
        {
            if(!buffs[i] || !CoopShowsEffect(buffs[i].GetEffectType()))
            {
                continue;
            }
            piece = IntToString((int)buffs[i].GetEffectType()) + ":";
            if(StrFindFirst("," + text, "," + piece) >= 0)
            {
                continue;
            }
            if(text != "")
            {
                text += ",";
            }
            text += piece + RoundF(buffs[i].GetInitialDurationAfterResists());
        }
        if(text == "")
        {
            return "-";
        }
        return text;
    }

    // Another player's effects that show (OwnShownEffects) on their character here, as long as they last there; taken
    // off (not forced: a knockdown ends as it would) when they ended there.
    private function ApplyGhostEffects(p : r_RemotePlayer, text : string)
    {
        var params : SCustomEffectParams;
        var effects : array<int>;
        var lengths : array<float>;
        var piece : string;
        var i : int;

        if(!p.ghost)
        {
            p.shownEffects.Clear();
            return;
        }
        if(p.shownOn != p.ghost)
        {
            p.shownEffects.Clear();
            p.shownOn = p.ghost;
        }
        while(text != "" && text != "-")
        {
            piece = text;
            text = "";
            if(StrFindFirst(piece, ",") >= 0)
            {
                text = StrAfterFirst(piece, ",");
                piece = StrBeforeFirst(piece, ",");
            }
            effects.PushBack(StringToInt(StrBeforeFirst(piece, ":"), 0));
            lengths.PushBack(StringToFloat(StrAfterFirst(piece, ":"), 0));
        }
        for(i = p.shownEffects.Size() - 1; i >= 0; i -= 1)
        {
            if(!effects.Contains(p.shownEffects[i]))
            {
                p.ghost.RemoveBuff((EEffectType)p.shownEffects[i], false, "W3CoopShown");
                p.shownEffects.Erase(i);
                ghostEffectsEnded += 1;
            }
        }
        for(i = 0; i < effects.Size(); i += 1)
        {
            if(effects[i] <= 0 || p.shownEffects.Contains(effects[i]))
            {
                continue;
            }
            p.shownEffects.PushBack(effects[i]);
            ghostEffectsShown += 1;
            if(p.ghost.HasBuff((EEffectType)effects[i]))
            {
                continue;
            }
            params.effectType = (EEffectType)effects[i];
            params.creator = p.ghost;
            params.sourceName = "W3CoopShown";
            params.duration = lengths[i] + 1;
            if(lengths[i] < 0)
            {
                params.duration = 30;
            }
            p.ghost.AddEffectCustom(params);
        }
    }

    // another player's horse where they left it (SendParkedHorse), for their Witcher Online horse here (remotePlayer.ws)
    private function OnParkedHorse(sender : string)
    {
        var p : r_RemotePlayer;

        parkedHeard += 1;
        FollowLeaderClock(sender, WO_Str(9));  // before the lookup: a leader far away has no record here
        p = mpghosts_getPlayer(sender);
        if(!p)
        {
            return;
        }
        p.parkedHorse = WO_Str(2) == "1";
        if(p.parkedHorse)
        {
            p.parkedPos = Vector(StringToFloat(WO_Str(3), 0), StringToFloat(WO_Str(4), 0), StringToFloat(WO_Str(5), 0));
            p.parkedYaw = StringToFloat(WO_Str(6), 0);
        }
        p.parkedAt = WO_Now();
        if(WO_Str(7) != "")
        {
            ApplyGhostEffects(p, WO_Str(7));
            if(sender == leaderName)
            {
                leaderListsEffects = true;
            }
        }
        CheckVersion(sender, WO_Str(8));
        SetScenePresence(p, WO_Str(10) != "" && WO_Str(10) != "0", WO_Str(10) == "2" || WO_Str(10) == "3", WO_Str(10) == "2");
    }

    // A party member watching a cutscene cannot fight back, dodge or answer: the others are told, and the
    // leader's monsters leave their character alone until it is over.
    private function SetScenePresence(p : r_RemotePlayer, nowInScene : bool, isCutscene : bool, isCinematic : bool)
    {
        var changed : bool;

        changed = nowInScene != p.inScene;
        p.inScene = nowInScene;
        p.inCutscene = isCutscene;
        if(isCinematic && !p.inCinematic)
        {
            p.cinematicAt = WO_Now();
        }
        p.inCinematic = isCinematic;
        if(changed)
        {
            p.sceneAt = WO_Now();
            p.cinematicTold = false;
        }
        if(!SharesMyParty(p.username))
        {
            return;
        }
        // also when a conversation breaks into a cutscene halfway
        if(isCinematic && !p.cinematicTold)
        {
            p.cinematicTold = true;
            theGame.GetGuiManager().ShowNotification(p.username + " is watching a cutscene");
            if(p.username != leaderName)
            {
                OfferToWait(p);
            }
        }
        if(!changed)
        {
            return;
        }
        LogSync("CS", 0, (int)nowInScene, p.username);
        if(nowInScene)
        {
            scenesHeard += 1;
            if(wasHost)
            {
                sceneTargetsTurned += 1;
                DropHurtsOf(p.username);
                ShowGhostTo(p.ghost, false);
            }
            return;
        }
        if(waitAsked == p.username)
        {
            waitAsked = "";
        }
        if(wasHost)
        {
            noticeGhostOf = p.username;   // the scene is over; the monsters see them again once it is armed
            noticeGhostAt = WO_Now() + 0.3;
        }
    }

    private var noticeGhostOf : string;
    private var noticeGhostAt : float;

    private function NoticeGhostDue(now : float)
    {
        var ghost : CActor;

        if(noticeGhostAt <= 0 || now < noticeGhostAt)
        {
            return;
        }
        noticeGhostAt = 0;
        ghost = GhostOf(noticeGhostOf);
        noticeGhostOf = "";
        ShowGhostTo(ghost, true);
    }

    // Monsters are told to forget this character while its player watches a cutscene - ArmGhosts stops it being
    // picked, but one in the middle of a fight keeps the target it has - and to notice it again afterwards, or
    // they would stand around with a target they no longer see.
    private function ShowGhostTo(ghost : CActor, visible : bool)
    {
        var i : int;

        if(!ghost)
        {
            return;
        }
        for(i = 0; i < hostEnemies.Size(); i += 1)
        {
            if(hostEnemies[i].npc)
            {
                if(visible)
                {
                    hostEnemies[i].npc.NoticeActor(ghost);
                }
                else
                {
                    hostEnemies[i].npc.ForgetActor(ghost);
                }
            }
        }
    }

    // Asked once per cutscene of theirs, and only when this player is near enough for it to matter and free to
    // answer (not fighting, not in a scene of their own, no other window open).
    private function OfferToWait(p : r_RemotePlayer)
    {
        var guiManager : CR4GuiManager;

        if(waitingFor != "" || waitAsked == p.username || !p.inCinematic)
        {
            return;
        }
        if(VecDistance(p.pos, thePlayer.GetWorldPosition()) > 60)
        {
            return;
        }
        guiManager = theGame.GetGuiManager();
        if(!thePlayer.IsAlive() || thePlayer.IsInCombat() || InSceneHere() || guiManager.IsAnyMenu()
            || guiManager.GetPopup('MessagePopup'))
        {
            return;
        }
        waitAsked = p.username;
        waitsOffered += 1;
        LogSync("CW", 0, 0, p.username);
        guiManager.ShowUserDialogAdv(W3CoopWaitMessageId(), "W3Coop", p.username
            + " is watching a cutscene. Wait for them?", false, UDB_YesNo);
    }

    // A member is asked about its leader's cutscene once it is clear that this game will not play it as well: following
    // is off, or it did not work out.
    private function OfferToWaitForLeader(now : float)
    {
        var p : r_RemotePlayer;

        if(followPath != "" || currentScene != "" || waitingFor != "" || waitAsked == leaderName)
        {
            return;
        }
        p = mpghosts_getPlayer(leaderName);
        if(p && p.inCinematic && now - p.cinematicAt > 2.5 && now - p.cinematicAt < 15.0)
        {
            OfferToWait(p);
        }
    }

    // the answer to that question (CR4GuiManager.UserDialogCallback)
    public function OnWaitAnswer(yes : bool)
    {
        if(!yes || waitAsked == "")
        {
            return;
        }
        waitingFor = waitAsked;
        waitingUntil = WO_Now() + 180;
        waitsTaken += 1;
        LogSync("CP", 1, 0, waitingFor);
        thePlayer.BlockAllActions('W3CoopWait', true);
        theGame.GetGuiManager().ShowNotification("Waiting for " + waitingFor + "'s cutscene");
    }

    // Held until their scene is over. Let go when it is, when something attacks this player (so nobody is held
    // still through a fight), when their game goes quiet, when they leave the party, after three minutes, or on
    // death. The world keeps running while this player waits, which is what lets this run at all.
    private function HoldForScene(now : float)
    {
        var p : r_RemotePlayer;
        var done : bool;

        if(waitingFor == "")
        {
            return;
        }
        p = mpghosts_getPlayer(waitingFor);
        if(!p || !SharesMyParty(waitingFor) || !p.inScene || now > waitingUntil || !thePlayer.IsAlive())
        {
            done = true;
        }
        else if(now - p.parkedAt > 10)
        {
            done = true;   // their game has gone quiet; waiting longer would be waiting for nothing
        }
        else if(thePlayer.IsInCombat() || SomethingHostileLives())
        {
            done = true;   // something came for this player: fighting beats waiting
        }
        if(!done)
        {
            return;
        }
        LogSync("CP", 0, 0, waitingFor);
        waitingFor = "";
        waitingUntil = 0;
        thePlayer.BlockAllActions('W3CoopWait', false);
    }

    // The game's list of hostile enemies takes its time to forget: after a fight it holds the dead, and copies that were
    // taken away, so its size alone ended a wait the moment it began.
    private function SomethingHostileLives() : bool
    {
        var hostiles : array<CActor>;
        var i : int;

        hostiles = thePlayer.GetHostileEnemies();
        for(i = 0; i < hostiles.Size(); i += 1)
        {
            if(hostiles[i] && hostiles[i].IsAlive() && VecDistance(hostiles[i].GetWorldPosition(), thePlayer.GetWorldPosition()) < 40.0)
            {
                return true;
            }
        }
        return false;
    }

    public function SceneNow() : string
    {
        return currentScene;
    }

    public function LeaderSceneSeen() : string
    {
        return leaderSceneSeen;
    }

    public function WaitingForScene() : string
    {
        return waitingFor;
    }

    public function PlayerInScene(user : string) : bool
    {
        var players : array<r_RemotePlayer>;
        var i : int;

        if(user == "")
        {
            return false;
        }
        players = theGame.r_getMultiplayerClient().getPlayers();
        for(i = 0; i < players.Size(); i += 1)
        {
            if(players[i])
            {
                if(players[i].username == user)
                {
                    return players[i].inScene;
                }
            }
        }
        return false;
    }



    // A member's time of day follows its leader's, whatever the distance or region (Witcher Online does this too,
    // but only while the leader is near and in the same region, because its clock rides in the near-player
    // snapshot). Left alone within 90 s, as there: the two clocks run at the same speed, and a few seconds apart
    // is nothing to anyone.
    private function FollowLeaderClock(sender : string, text : string)
    {
        var client : r_MultiplayerClient;
        var theirs, mine, day : int;

        if(text == "" || sender == "")
        {
            return;
        }
        client = theGame.r_getMultiplayerClient();
        if(!client.getInParty() || client.getJoinedParty() != sender)
        {
            return;
        }
        theirs = StringToInt(text, -1);
        mine = GameTimeToSeconds(theGame.GetGameTime());
        LogSync("CH", 0, theirs - mine, sender);
        if(theirs < 0)
        {
            return;
        }
        if(AbsF(mine - theirs) <= 90)
        {
            return;
        }
        clocksFollowed += 1;
        LogSync("CL", 0, theirs - mine, "");
        day = theirs / 86400;
        theGame.SetGameTime(GameTimeCreate(day, (theirs / 3600) % 24, (theirs / 60) % 60, theirs % 60), true);
    }

    // A player near for 15 s without a presence message (sent every 2 s since 0.3.1): it runs an older W3Coop, or the
    // host's server is older than 0.3.1 (4 co-op channels: the newer messages are dropped). Said once on screen.
    private function CheckSilentPlayers(now : float)
    {
        var players : array<r_RemotePlayer>;
        var i, k : int;
        var text : string;

        if(now - lastSilenceCheck < 1)
        {
            return;
        }
        lastSilenceCheck = now;
        players = theGame.r_getMultiplayerClient().getPlayers();
        for(i = 0; i < players.Size(); i += 1)
        {
            if(!players[i])
            {
                continue;
            }
            k = nearUsers.FindFirst(players[i].username);
            // (gone, dead or loading: its game sends nothing at all then; a new 15 s when it is back)
            if(!players[i].ghost || !players[i].isAlive || now - players[i].lastUpdate > 3)
            {
                if(k >= 0)
                {
                    nearUsers.Erase(k);
                    nearSince.Erase(k);
                }
                continue;
            }
            if(k < 0)
            {
                nearUsers.PushBack(players[i].username);
                nearSince.PushBack(now);
                continue;
            }
            if(now - MaxF(nearSince[k], players[i].parkedAt) < 15 || silenceWarned.Contains(players[i].username))
            {
                continue;
            }
            if(players[i].inScene)
            {
                continue;
            }
            silenceWarned.PushBack(players[i].username);
            silenceWarnings += 1;
            text = players[i].username + " sends no W3Coop " + CoopVersion() + " updates: they run an older W3Coop, or the "
                + "host's server is older (the host runs Host co-op.cmd of " + CoopVersion() + "). Horses, effects and versions "
                + "aren't shown until then.";
            theGame.GetGuiManager().ShowNotification(text);
            LogSync("VS", 0, 0, CoopEncode(text));
        }
    }

    // A member left behind when its leader fast-travels (to another region, or 200 m or more at once) is asked whether
    // to follow; yes travels to the leader as Witcher Online's teleport command does. Asked once the leader's new
    // place held 3 s and the member is free (alive, no combat, scene, menu or dialog); dropped after a minute.
    private function CheckLeaderTravel(now : float, role : int)
    {
        var client : r_MultiplayerClient;
        var globals : array<r_RemotePlayer>;
        var leader : r_RemotePlayer;
        var guiManager : CR4GuiManager;
        var text : string;
        var i : int;

        if(travelGoAt > 0 && now >= travelGoAt)
        {
            travelGoAt = 0;
            travelGone += 1;
            LogSync("TG", 0, 0, travelLeader);
            mpghosts_teleport(travelLeader);
            return;
        }
        if(now - travelSampledAt < 1)
        {
            return;
        }
        travelSampledAt = now;
        client = theGame.r_getMultiplayerClient();
        if(role == 2)
        {
            globals = client.getGlobalPlayers();
            for(i = 0; i < globals.Size(); i += 1)
            {
                if(globals[i] && globals[i].username == client.getJoinedParty())
                {
                    leader = globals[i];
                }
            }
        }
        if(!leader || leader.area == 0)
        {
            // Keep where it was. A leader in a loading screen leaves the player list, or reports no area at all,
            // and forgetting here meant its arrival elsewhere looked like a new leader instead of a journey - so
            // nobody was ever asked to follow a fast travel, which is a loading screen by definition.
            return;
        }
        if(leader.username != travelLeader)
        {
            travelLeader = leader.username;
            travelArea = leader.area;
            travelPos = leader.pos;
            travelJumpAt = 0;
            return;
        }
        if(leader.area != travelArea || VecDistance(leader.pos, travelPos) >= 200)
        {
            travelJumpAt = now;
        }
        travelArea = leader.area;
        travelPos = leader.pos;

        if(travelJumpAt == 0 || now - travelJumpAt < 3)
        {
            return;
        }
        if(now - travelJumpAt > 60
            || (leader.area == WO_CurrentAreaCode() && VecDistance(leader.pos, thePlayer.GetWorldPosition()) < 100))
        {
            travelJumpAt = 0;
            return;
        }
        guiManager = theGame.GetGuiManager();
        if(!thePlayer.IsAlive() || thePlayer.IsInCombat() || thePlayer.IsInNonGameplayCutscene() || theGame.IsDialogOrCutscenePlaying()
            || guiManager.IsAnyMenu() || guiManager.GetPopup('MessagePopup') || client.WO_GetTeleporting())
        {
            return;
        }
        travelJumpAt = 0;
        travelOffers += 1;
        if(leader.area == WO_CurrentAreaCode())
        {
            text = leader.username + " traveled " + FloatToStringPrec(VecDistance2D(leader.pos, thePlayer.GetWorldPosition()), 0)
                + " m away. Travel to them?";
        }
        else
        {
            text = leader.username + " traveled to another region. Travel to them?";
        }
        LogSync("TO", 0, 0, CoopEncode(text));
        guiManager.ShowUserDialogAdv(W3CoopTravelMessageId(), "W3Coop", text, false, UDB_YesNo);
    }

    // the answer to CheckLeaderTravel's question (CR4GuiManager.UserDialogCallback)
    public function OnTravelAnswer(yes : bool)
    {
        if(!yes)
        {
            LogSync("TA", 0, 0, travelLeader + " no");
            return;
        }
        LogSync("TA", 0, 1, travelLeader + " yes");
        if(travelLeader == "")
        {
            return;
        }
        // off the horse first: a teleport in the same frame as the dismount carries the horse along
        if(thePlayer.IsUsingVehicle())
        {
            thePlayer.DismountVehicle(thePlayer.GetUsedVehicle(), DT_instant);
        }
        travelGoAt = WO_Now() + 0.5;
    }

    // Interacting with another player (ghostPlayer.ws): asks to join their party, or to leave it, in the game's own
    // dialog. Witcher Online's radial menu, which carries this, renders no entries on Remastered.
    public function OfferParty(ghost : CActor)
    {
        var client : r_MultiplayerClient;
        var players : array<r_RemotePlayer>;
        var guiManager : CR4GuiManager;
        var user : string;
        var i : int;

        client = theGame.r_getMultiplayerClient();
        players = client.getPlayers();
        for(i = 0; i < players.Size(); i += 1)
        {
            if(players[i])
            {
                if(players[i].ghost == ghost)
                {
                    user = players[i].username;
                }
            }
        }
        if(user == "")
        {
            return;
        }
        guiManager = theGame.GetGuiManager();
        if(guiManager.GetPopup('MessagePopup'))
        {
            return;
        }
        partyAsked = user;
        askLeaveAt = 0;
        // in their party: trading first, then leaving it (both were theirs in the menu that no longer draws)
        if(client.getInParty() && client.getJoinedParty() == user)
        {
            guiManager.ShowUserDialogAdv(W3CoopTradeMessageId(), "W3Coop", "Trade with " + user + "?", false, UDB_YesNo);
            return;
        }
        guiManager.ShowUserDialogAdv(W3CoopPartyMessageId(), "W3Coop", "Join " + user + "'s party? Then their world's "
            + "monsters and quest progress count for you both.", false, UDB_YesNo);
    }

    // the answer to the trading question (CR4GuiManager.UserDialogCallback): no leads to the party question, which
    // cannot be put up from inside the answer to the one closing, so Tick does it
    public function OnTradeAnswer(yes : bool)
    {
        var ghost : CActor;

        if(partyAsked == "")
        {
            return;
        }
        if(!yes)
        {
            askLeaveAt = WO_Now() + 0.3;
            return;
        }
        ghost = GhostOf(partyAsked);
        partyAsked = "";
        if(ghost)
        {
            theGame.r_getMultiplayerClient().tradeWithPlayer(ghost);
        }
    }

    private function AskLeaveParty(now : float)
    {
        var guiManager : CR4GuiManager;

        if(askLeaveAt == 0 || now < askLeaveAt)
        {
            return;
        }
        askLeaveAt = 0;
        guiManager = theGame.GetGuiManager();
        if(partyAsked == "" || guiManager.GetPopup('MessagePopup'))
        {
            return;
        }
        guiManager.ShowUserDialogAdv(W3CoopPartyMessageId(), "W3Coop", "Leave " + partyAsked + "'s party?", false, UDB_YesNo);
    }

    // the answer to OfferParty's question (CR4GuiManager.UserDialogCallback)
    public function OnPartyAnswer(yes : bool)
    {
        var client : r_MultiplayerClient;

        if(!yes || partyAsked == "")
        {
            return;
        }
        client = theGame.r_getMultiplayerClient();
        if(client.getInParty() && client.getJoinedParty() == partyAsked)
        {
            client.leaveParty();
        }
        else
        {
            client.joinParty(partyAsked);
        }
        partyAsked = "";
    }

    private function OwnVersion() : string
    {
        if(versionOverride != "")
        {
            return versionOverride;
        }
        return CoopVersion();
    }

    // another player near runs another W3Coop version (none sent: older than 0.3.1): said once on screen, for each
    // version it runs
    private function CheckVersion(sender : string, theirs : string)
    {
        var key, text : string;

        if(theirs == "")
        {
            theirs = "older than 0.3.1";
        }
        if(theirs == OwnVersion())
        {
            return;
        }
        key = sender + ":" + theirs;
        if(versionWarned.Contains(key))
        {
            return;
        }
        versionWarned.PushBack(key);
        versionWarnings += 1;
        text = sender + " plays W3Coop " + theirs + ", you " + OwnVersion() + ". Play with the same version: other versions "
            + "work only in part.";
        theGame.GetGuiManager().ShowNotification(text);
        LogSync("VW", 0, 0, CoopEncode(text));
    }

    // This player threw a bomb ("b", the item) or shot a projectile ("p", its template: a crossbow bolt): the other
    // players' games throw or shoot a harmless copy from this player's character there (ReplayThrow); its hits on
    // shared monsters reach the leader as this player's claims. "pt epoch n {seq kind what fromX fromY fromZ toX toY toZ
    // angle speed range}": those of the last 1.5 s, sent at once (two in one frame would leave only the last).
    public function OnOwnThrow(kind : string, what : string, from : Vector, to : Vector, angle : float, speed : float, range : float)
    {
        if(what == "")
        {
            return;
        }
        EnsureIds();
        throwSeq += 1;
        throwAts.PushBack(WO_Now());
        throwTexts.PushBack(throwSeq + " " + kind + " " + CoopEncode(what)
            + " " + FloatToStringPrec(from.X, 2) + " " + FloatToStringPrec(from.Y, 2) + " " + FloatToStringPrec(from.Z, 2)
            + " " + FloatToStringPrec(to.X, 2) + " " + FloatToStringPrec(to.Y, 2) + " " + FloatToStringPrec(to.Z, 2)
            + " " + FloatToStringPrec(angle, 1) + " " + FloatToStringPrec(speed, 1) + " " + FloatToStringPrec(range, 1));
        throwsSent += 1;
        lastThrow = throwTexts[throwTexts.Size() - 1];
        ClearThrows(throwAts[throwAts.Size() - 1]);
        SendThrows();
    }

    private function SendThrows()
    {
        var text : string;
        var i : int;

        text = "";
        for(i = 0; i < throwTexts.Size(); i += 1)
        {
            text += " " + throwTexts[i];
        }
        WO_Send("coop pt " + epoch + " " + throwTexts.Size() + text);
    }

    // throws older than 1.5 s leave the message; once none is left it goes out empty, so that a stale one is never
    // played for a player who comes near later
    private function ClearThrows(now : float)
    {
        var dropped : bool;

        while(throwAts.Size() > 0)
        {
            if(now - throwAts[0] <= 1.5)
            {
                break;
            }
            throwAts.Erase(0);
            throwTexts.Erase(0);
            dropped = true;
        }
        if(dropped && throwTexts.Size() == 0)
        {
            SendThrows();
        }
    }

    private function OnThrows(sender : string, count : int)
    {
        var who, n, i, idx, seq, last, senderEpoch : int;
        var from, to : Vector;
        var ghost : CActor;

        senderEpoch = StringToInt(WO_Str(1), 0);
        n = StringToInt(WO_Str(2), 0);
        who = throwUsers.FindFirst(sender);
        if(who < 0)
        {
            throwUsers.PushBack(sender);
            throwEpochs.PushBack(senderEpoch);
            throwLastSeqs.PushBack(0);
            who = throwUsers.Size() - 1;
        }
        if(throwEpochs[who] != senderEpoch)
        {
            throwEpochs[who] = senderEpoch;
            throwLastSeqs[who] = 0;
        }
        last = throwLastSeqs[who];
        ghost = GhostOf(sender);
        idx = 3;
        for(i = 0; i < n && idx + 11 < count; i += 1)
        {
            seq = StringToInt(WO_Str(idx), 0);
            if(seq > last)
            {
                throwLastSeqs[who] = Max(throwLastSeqs[who], seq);
                from = Vector(StringToFloat(WO_Str(idx + 3), 0), StringToFloat(WO_Str(idx + 4), 0), StringToFloat(WO_Str(idx + 5), 0));
                to = Vector(StringToFloat(WO_Str(idx + 6), 0), StringToFloat(WO_Str(idx + 7), 0), StringToFloat(WO_Str(idx + 8), 0));
                if(ghost && VecDistance(ghost.GetWorldPosition(), thePlayer.GetWorldPosition()) < 80)
                {
                    ReplayThrow(ghost, WO_Str(idx + 1), CoopDecode(WO_Str(idx + 2)), from, to, StringToFloat(WO_Str(idx + 9), 0),
                        StringToFloat(WO_Str(idx + 10), 0), StringToFloat(WO_Str(idx + 11), 0));
                }
            }
            idx += 12;
        }
    }

    // a copy of another player's bomb or shot, thrown by their character here; its damage is dropped (OnBeforeDamage)
    private function ReplayThrow(ghost : CActor, kind : string, what : string, from : Vector, to : Vector, angle : float, speed : float,
        range : float)
    {
        var template : CEntityTemplate;
        var proj : W3AdvancedProjectile;
        var bomb : W3Petard;
        var ids : array<SItemUniqueId>;
        var inv : CInventoryComponent;

        if(kind == "b")
        {
            inv = ghost.GetInventory();
            if(inv)
            {
                ids = inv.AddAnItem(WO_ToName(what), 1, true, true);
            }
            if(ids.Size() > 0)
            {
                bomb = (W3Petard)inv.GetDeploymentItemEntity(ids[0], from, VecToRotation(to - from));
            }
            if(!bomb)
            {
                throwCopyFailures += 1;
                lastError = "bomb '" + what + "' could not be thrown";
                return;
            }
            bomb.Initialize(ghost, ids[0]);
            bomb.ThrowProjectile(to);
        }
        else
        {
            template = (CEntityTemplate)LoadResource(what, true);
            if(template)
            {
                proj = (W3AdvancedProjectile)theGame.CreateEntity(template, from, VecToRotation(to - from));
            }
            if(!proj)
            {
                throwCopyFailures += 1;
                lastError = "shot '" + what + "' could not be fired";
                return;
            }
            proj.Init(ghost);
            proj.projDMG = 0;
            proj.projSilverDMG = 0;
            proj.projEfect = EET_Undefined;
            proj.ShootProjectileAtPosition(angle, speed, to, range);
        }
        throwCopies += 1;
    }

    private function OnSnapshot(sender : string, count : int)
    {
        var templates : array<string>;
        var seen : array<int>;
        var pos : Vector;
        var moveAnim : name;
        var hitBy, projTpl, attackTarget, attackTask, attackAnimText, moveText, moveKind : string;
        var attackAnimAt, moveAt : float;
        var animTime, moveAnimText, cutText, attackFx, attackGraph : string;
        var attackCut : bool;
        var snapshotEpoch, snapshotSeq, n, i, idx, netId, tplIndex, attackSeq, hitSeq, hitReaction, moveSeq, moveParam, projSeq, projIndex : int;
        var hp, yaw, projAngle, projSpeed, projRange : float;
        var projFrom, projTo : Vector;
        var alive : bool;
        var app : string;
        var now, gap : float;

        if(GetRole() != 2 || sender != leaderName || count < 4)
        {
            return;
        }

        snapshotEpoch = StringToInt(WO_Str(1), 0);
        snapshotSeq = StringToInt(WO_Str(2), 0);
        if(snapshotEpoch == leaderEpoch)
        {
            // a delayed snapshot must not undo newer state (or release puppets from an old area)
            if(snapshotSeq < lastSnapshotSeq)
            {
                return;
            }
            lastSnapshotSeq = snapshotSeq;
        }

        // Which run of the leader's game is speaking, learned wherever this player happens to be standing. The
        // journal, the facts and the quest rewards are all stamped with it and refuse anything that does not
        // match, so taking it only within the monster-sharing range left a member that joined from another
        // region - or whose leader reloaded while the two were apart - with no quest progress at all until
        // they stood together again. Monsters are the part that needs them close, and that is the check below.
        if(snapshotEpoch != leaderEpoch)
        {
            // the leader restarted: its enemy ids and hit acknowledgements start over
            ReleaseAll();
            pendingHits.Clear();
            hurtAck = 0;
            leaderEpoch = snapshotEpoch;
            fallen.Clear();
            lastSnapshotSeq = snapshotSeq;
            // Its fact sums start over with it, so what the last run put here counts as this game's own from
            // now on. Without this a leader that reloads an earlier save would pull a member back to it.
            factShareIds.Clear();
            factShareVals.Clear();
        }

        if(StringToInt(WO_Str(3), 0) != WO_CurrentAreaCode() || !LeaderNear())
        {
            ReleaseAll();
            return;
        }
        now = WO_Now();
        gap = now - lastSnapshotAt;
        if(lastSnapshotAt > 0)
        {
            if(gap > 0.005)
            {
                if(gap < 1.0)
                {
                    snapPeriod = snapPeriod * 0.7 + gap * 0.3;
                }
            }
        }
        lastSnapshotAt = now;

        idx = 4;
        n = StringToInt(WO_Str(idx), 0);
        idx += 1;
        for(i = 0; i < n && idx + 2 < count; i += 1)
        {
            if(WO_Str(idx) == theGame.r_getMultiplayerClient().getUsername() && StringToInt(WO_Str(idx + 1), 0) == session)
            {
                PruneHits(StringToInt(WO_Str(idx + 2), 0));
            }
            idx += 3;
        }

        n = StringToInt(WO_Str(idx), 0);
        idx += 1;
        for(i = 0; i < n && idx < count; i += 1)
        {
            templates.PushBack(CoopDecode(WO_Str(idx)));
            idx += 1;
        }

        n = StringToInt(WO_Str(idx), 0);
        idx += 1;
        for(i = 0; i < n && idx + 16 < count; i += 1)
        {
            netId = StringToInt(WO_Str(idx), 0);
            tplIndex = StringToInt(WO_Str(idx + 1), 0);
            app = CoopDecode(WO_Str(idx + 2));
            pos.X = StringToFloat(WO_Str(idx + 3), 0);
            pos.Y = StringToFloat(WO_Str(idx + 4), 0);
            pos.Z = StringToFloat(WO_Str(idx + 5), 0);
            pos.W = 1;
            yaw = StringToFloat(WO_Str(idx + 6), 0);
            hp = StringToFloat(WO_Str(idx + 7), 0);
            alive = WO_Str(idx + 8) == "1";
            attackSeq = StringToInt(WO_Str(idx + 9), 0);
            // "task|anim", or just the animation from an older leader (see AttackText)
            attackTask = "";
            attackAnimText = CoopDecode(WO_Str(idx + 10));
            if(StrFindFirst(attackAnimText, "|") >= 0)
            {
                attackTask = StrBeforeFirst(attackAnimText, "|");
                attackAnimText = StrAfterFirst(attackAnimText, "|");
            }
            attackAnimAt = 0;
            attackCut = false;
            attackFx = "";
            attackGraph = "";
            if(StrFindFirst(attackAnimText, "|") >= 0 && StrAfterFirst(attackAnimText, "|") != "")
            {
                leaderNamesAnims = true;
            }
            if(StrFindFirst(attackAnimText, "|") >= 0)
            {
                animTime = StrAfterFirst(attackAnimText, "|");
                attackAnimText = StrBeforeFirst(attackAnimText, "|");
                if(StrFindFirst(animTime, "|") >= 0)
                {
                    cutText = StrAfterFirst(animTime, "|");
                    animTime = StrBeforeFirst(animTime, "|");
                    if(StrFindFirst(cutText, "|") >= 0)
                    {
                        attackFx = StrAfterFirst(cutText, "|");
                        cutText = StrBeforeFirst(cutText, "|");
                    }
                    if(StrFindFirst(attackFx, "|") >= 0)
                    {
                        attackGraph = StrAfterFirst(attackFx, "|");
                        attackFx = StrBeforeFirst(attackFx, "|");
                    }
                    attackCut = cutText == "1";
                }
                attackAnimAt = StringToFloat(animTime, 0);
            }
            if(attackAnimText == "None")
            {
                attackAnimText = "";
            }
            hitSeq = StringToInt(WO_Str(idx + 11), 0);
            hitBy = CoopDecode(WO_Str(idx + 12));
            hitReaction = StringToInt(WO_Str(idx + 13), 0);
            moveSeq = StringToInt(WO_Str(idx + 14), 0);
            moveAnim = '';
            moveKind = "";
            moveParam = -1;
            moveAnimText = "";
            moveAt = 0;
            moveText = WO_Str(idx + 15);
            if(StrFindFirst(moveText, ":") >= 0)
            {
                // kind:param:anim (0.2.1 and older) or kind:param:anim:time
                moveKind = StrBeforeFirst(moveText, ":");
                moveText = StrAfterFirst(moveText, ":");
                moveParam = StringToInt(StrBeforeFirst(moveText, ":"), -1);
                moveAnimText = StrAfterFirst(moveText, ":");
                if(StrFindFirst(moveAnimText, ":") >= 0)
                {
                    moveAt = StringToFloat(StrAfterFirst(moveAnimText, ":"), 0);
                    moveAnimText = StrBeforeFirst(moveAnimText, ":");
                }
                if(moveAnimText == "None")
                {
                    moveAnimText = "";
                }
            }
            else if(moveText != "-")
            {
                moveAnim = WO_NameAt(idx + 15);
            }
            attackTarget = CoopDecode(WO_Str(idx + 16));
            idx += 17;
            projSeq = StringToInt(WO_Str(idx), 0);
            idx += 1;
            projTpl = "";
            if(projSeq != 0)
            {
                if(idx + 9 >= count)
                {
                    break;
                }
                projIndex = StringToInt(WO_Str(idx), 0);
                if(projIndex >= 0 && projIndex < templates.Size())
                {
                    projTpl = templates[projIndex];
                }
                projFrom = Vector(StringToFloat(WO_Str(idx + 1), 0), StringToFloat(WO_Str(idx + 2), 0), StringToFloat(WO_Str(idx + 3), 0));
                projTo = Vector(StringToFloat(WO_Str(idx + 4), 0), StringToFloat(WO_Str(idx + 5), 0), StringToFloat(WO_Str(idx + 6), 0));
                projAngle = StringToFloat(WO_Str(idx + 7), 0);
                projSpeed = StringToFloat(WO_Str(idx + 8), 0);
                projRange = StringToFloat(WO_Str(idx + 9), 0);
                idx += 10;
            }

            if(tplIndex >= 0 && tplIndex < templates.Size())
            {
                ApplyEnemy(netId, templates[tplIndex], app, pos, yaw, hp, alive, attackSeq, attackTask, attackAnimText, attackAnimAt, attackCut, hitSeq, hitBy, hitReaction,
                    moveSeq, moveAnim, moveKind, moveParam, moveAnimText, moveAt, attackTarget, attackGraph);
                ApplyFx(netId, attackFx);
                if(projSeq != 0 && projTpl != "")
                {
                    ApplyProjectile(netId, projSeq, projTpl, projFrom, projTo, projAngle, projSpeed, projRange);
                }
                seen.PushBack(netId);
            }
        }

        for(i = puppets.Size() - 1; i >= 0; i -= 1)
        {
            if(!seen.Contains(puppets[i].netId))
            {
                ReleasePuppet(puppets[i]);
                puppets.Erase(i);
            }
        }

        SuppressUnmatched();
    }

    private function OnHurts(sender : string, count : int)
    {
        var me, user, token : string;
        var listed : bool;
        var h : r_CoopHurt;
        var p : r_CoopPuppet;
        var now : float;
        var n, i, j, idx, seq, typeCount, effectCount, effectsAt : int;

        if(GetRole() != 2 || sender != leaderName || leaderEpoch == 0 || count < 3 || StringToInt(WO_Str(1), 0) != leaderEpoch)
        {
            return;
        }

        me = theGame.r_getMultiplayerClient().getUsername();
        now = WO_Now();
        n = StringToInt(WO_Str(2), 0);
        idx = 3;
        for(i = 0; i < n && idx + 6 < count; i += 1)
        {
            user = WO_Str(idx);
            seq = StringToInt(WO_Str(idx + 1), 0);
            typeCount = StringToInt(WO_Str(idx + 6), 0);
            effectsAt = idx + 7 + typeCount * 2;
            if(effectsAt >= count)
            {
                break;
            }
            effectCount = StringToInt(WO_Str(effectsAt), 0);
            if(effectsAt + 1 + effectCount > count)
            {
                break;
            }
            if(user == me)
            {
                listed = true;
                if(seq > hurtAck)
                {
                    h = new r_CoopHurt in this;
                    h.seq = seq;
                    h.netId = StringToInt(WO_Str(idx + 2), 0);
                    h.hitReaction = StringToInt(WO_Str(idx + 3), 0);
                    h.attackSeq = StringToInt(WO_Str(idx + 4), 0);
                    h.hitAnimTime = StringToFloat(WO_Str(idx + 5), 0);
                    for(j = 0; j < typeCount; j += 1)
                    {
                        h.types.PushBack(WO_NameAt(idx + 7 + j * 2));
                        h.values.PushBack(StringToFloat(WO_Str(idx + 8 + j * 2), 0));
                    }
                    for(j = 0; j < effectCount; j += 1)
                    {
                        token = WO_Str(effectsAt + 1 + j);
                        if(StrBeginsWith(token, "fx:"))
                        {
                            h.victimFx = WO_ToName(StrAfterFirst(token, ":"));
                        }
                        else if(token == "h")
                        {
                            h.viaHorse = true;
                        }
                        else if(StrFindFirst(token, ":") >= 0)
                        {
                            // type:duration:add:mul
                            h.direct = true;
                            h.effects.PushBack(StringToInt(StrBeforeFirst(token, ":"), 0));
                            token = StrAfterFirst(token, ":");
                            h.duration = StringToFloat(StrBeforeFirst(token, ":"), 0);
                            token = StrAfterFirst(token, ":");
                            h.valueAdd = StringToFloat(StrBeforeFirst(token, ":"), 0);
                            h.valueMul = StringToFloat(StrAfterFirst(token, ":"), 0);
                        }
                        else
                        {
                            h.effects.PushBack(StringToInt(token, 0));
                        }
                    }

                    // land it when this world's copy of the swing reaches the hit (immediately if this world
                    // missed that attack); a dodge before then avoids it
                    h.receivedAt = now;
                    h.due = now;
                    p = FindPuppet(h.netId);
                    if(p && p.alive && p.attackSeq == h.attackSeq && p.attackPlayedAt > 0)
                    {
                        h.due = MaxF(now, p.attackPlayedAt + MinF(h.hitAnimTime, 1.5));
                    }
                    else if(p && p.alive)
                    {
                        // The swing it belongs to has not arrived. It travels in another channel and can be
                        // overtaken, so landing it now is damage out of nowhere: it waits a moment for the swing
                        // (RetimeHurt lands it on that swing the instant it arrives) and lands anyway if none comes.
                        hurtsNoSwing += 1;
                        if(hurtWait > 0)
                        {
                            h.waiting = true;
                            h.due = now + hurtWait;
                        }
                    }
                    if(thePlayer.IsAlive() && now >= hurtGraceUntil)
                    {
                        delayedHurts.PushBack(h);
                    }
                    else
                    {
                        hurtsDroppedDead += 1;
                    }
                    hurtAck = seq;
                }
            }
            idx = effectsAt + 1 + effectCount;
        }
        leaderListsMyHurts = listed;
    }

    // A waiting hit whose swing has since arrived lands on that swing's own hit, as if it had come in order.
    private function RetimeHurt(h : r_CoopHurt, now : float)
    {
        var p : r_CoopPuppet;

        p = FindPuppet(h.netId);
        if(p && p.alive && p.attackSeq == h.attackSeq && p.attackPlayedAt > 0)
        {
            h.waiting = false;
            h.due = MaxF(now, p.attackPlayedAt + MinF(h.hitAnimTime, 1.5));
            hurtsRetimed += 1;
        }
    }

    private function ApplyDueHurts(now : float)
    {
        var i : int;

        if(delayedHurts.Size() > 0)
        {
            if(!thePlayer.IsAlive() || now < hurtGraceUntil)
            {
                hurtsDroppedDead += delayedHurts.Size();
                delayedHurts.Clear();
            }
        }

        for(i = 0; i < delayedHurts.Size(); i += 1)
        {
            if(delayedHurts[i].waiting)
            {
                RetimeHurt(delayedHurts[i], now);
            }
            if(delayedHurts[i].due <= now)
            {
                lastHurtDelay = now - delayedHurts[i].receivedAt;
                ApplyHurt(delayedHurts[i]);
                delayedHurts.Erase(i);
                i -= 1;
            }
        }
    }

    // The leader's monster hit this player's ghost: apply its raw damage here, with the monster's local copy
    // as attacker, so this game's armor, Quen and difficulty count. A hit landing mid-dodge misses.
    private function ApplyHurt(h : r_CoopHurt)
    {
        var action : W3DamageAction;
        var p : r_CoopPuppet;
        var attacker, victim : CActor;
        var before : float;
        var i : int;

        if(thePlayer.IsCurrentlyDodging())
        {
            hurtsDodged += 1;
            return;
        }

        p = FindPuppet(h.netId);
        if(p && p.alive)
        {
            attacker = p.npc;
        }

        if(h.direct)
        {
            ApplyDirectEffect(h, attacker);
            return;
        }

        victim = thePlayer;
        if(h.viaHorse && thePlayer.IsUsingHorse() && (CActor)thePlayer.GetUsedVehicle())
        {
            victim = (CActor)thePlayer.GetUsedVehicle();
            horseHurtsApplied += 1;
        }
        action = new W3DamageAction in theGame.damageMgr;
        action.Initialize(attacker, victim, theGame, "W3CoopHurt", (EHitReactionType)h.hitReaction, CPS_AttackPower, true, false, false, false);
        for(i = 0; i < h.types.Size(); i += 1)
        {
            action.AddDamage(h.types[i], h.values[i]);
        }
        // the monster's buffs; this game's immunities and resistances decide whether they take hold
        for(i = 0; i < h.effects.Size(); i += 1)
        {
            action.AddEffectInfo((EEffectType)h.effects[i]);
        }
        hurtEffectsApplied += h.effects.Size();
        before = thePlayer.GetStat(BCS_Vitality);
        theGame.damageMgr.ProcessAction(action);
        delete action;
        hurtDamageTaken += MaxF(0, before - thePlayer.GetStat(BCS_Vitality));
        hurtsApplied += 1;
        if(IsNameValid(h.victimFx))
        {
            thePlayer.PlayEffect(h.victimFx);
            victimFxPlayed += 1;
            LogSync("MW", h.netId, h.attackSeq, NameToString(h.victimFx));
        }
    }

    // A puppet's own effect on someone else here (its aura, a task of its own): the leader's world decides, and its
    // effects come forwarded (OnGhostEffect), so this one is dropped. Its effects on itself stay.
    public function DropsPuppetEffect(victim : CActor, creator : CGameplayEntity) : bool
    {
        var npc : CNewNPC;

        npc = (CNewNPC)creator;
        if(wasHost || applyingHurt || !npc || npc == victim || !IsPuppet(npc))
        {
            return false;
        }
        puppetEffectsDropped += 1;
        return true;
    }

    // an effect the leader's monster's task put straight on this player's ghost (OnGhostEffect), with its duration and
    // value; this game's immunities decide whether it takes hold
    private function ApplyDirectEffect(h : r_CoopHurt, attacker : CActor)
    {
        var params : SCustomEffectParams;
        var result : EEffectInteract;

        params.effectType = (EEffectType)h.effects[0];
        params.creator = attacker;
        if(attacker)
        {
            params.sourceName = attacker.GetName();
        }
        params.duration = h.duration;
        params.effectValue.valueAdditive = h.valueAdd;
        params.effectValue.valueMultiplicative = h.valueMul;
        applyingHurt = true;
        result = thePlayer.AddEffectCustom(params);
        applyingHurt = false;
        directEffectsApplied += 1;
        if(result == EI_Pass || result == EI_Override || result == EI_Cumulate)
        {
            directEffectsHeld += 1;
        }
        LogSync("MD", h.netId, h.attackSeq, IntToString(h.effects[0]) + "/" + result);
    }

    private function ApplyEnemy(netId : int, tpl : string, app : string, pos : Vector, yaw : float, hp : float, alive : bool,
        attackSeq : int, attackTask : string, attackAnimText : string, attackAnimAt : float, attackCut : bool, hitSeq : int, hitBy : string, hitReaction : int, moveSeq : int, moveAnim : name,
        moveKind : string, moveParam : int, moveAnimText : string, moveAt : float, attackTarget : string, attackGraph : string)
    {
        var p : r_CoopPuppet;
        var npc : CNewNPC;
        var spawned, played : bool;
        var fresh : Vector;
        var now, step : float;

        now = WO_Now();
        p = FindPuppet(netId);
        if(!p)
        {
            if(!alive || VecDistance(thePlayer.GetWorldPosition(), pos) > 70)
            {
                return;
            }

            npc = FindTwin(tpl, pos);
            if(npc)
            {
                twinsBound += 1;
            }
            else
            {
                npc = SpawnPuppet(tpl, app, pos, yaw);
                spawned = true;
            }
            if(!npc)
            {
                return;
            }
            p = MakePuppet(npc, netId, spawned);
            p.attackSeq = attackSeq;  // don't replay an attack, move or hit from before this puppet existed
            p.hitSeq = hitSeq;
            p.moveSeq = moveSeq;
        }
        p.seenAt = now;

        // hits by others (this player's own hits already reacted here)
        if(hitSeq != p.hitSeq)
        {
            p.hitSeq = hitSeq;
            if(p.alive && hitBy != "" && hitBy != theGame.r_getMultiplayerClient().getUsername())
            {
                MirrorHit(p, hitBy, hitReaction);
            }
        }

        if(attackSeq != p.attackSeq)
        {
            p.attackSeq = attackSeq;
            // (one already cut short isn't played)
            if(p.alive && (attackTask != "" || attackAnimText != "") && !attackCut)
            {
                p.attackAnimAt = attackAnimAt;
                p.attackAnimGotAt = WO_Now();
                PlayAttack(p, attackTask, attackAnimText, attackTarget, attackGraph);
            }
        }
        else if(attackAnimText != "" && attackAnimText != p.attackAnimText && !p.attackCut)
        {
            // the animation follows its task's start; a later one is the attack's next part (a counter: its dodge, then
            // its lunge)
            p.attackAnimAt = attackAnimAt;
            p.attackAnimGotAt = WO_Now();
            if(p.attackAnimText == "")
            {
                p.attackAnimText = attackAnimText;
                CompareAttackAnims(p);
                SlotAttack(p, false);
            }
            else
            {
                p.attackAnimText = attackAnimText;
                SlotAttack(p, true);
            }
        }
        if(attackSeq == p.attackSeq && attackCut && !p.attackCut)
        {
            p.attackCut = true;
            if(p.slotAttackAt >= p.attackPlayedAt)
            {
                StopSlotAttack(p);
            }
        }
        // its 3-state attack's end phase began on the leader (or a hit cut it short)
        if(attackSeq == p.attackSeq && GraphPlays(p) && !p.graphEnded
            && (StrAfterLast(attackGraph, ":") == "1" || p.attackCut))
        {
            EndGraphAttack(p, StringToInt(StrBeforeLast(StrAfterFirst(attackGraph, ":"), ":"), -1));
        }

        // the newest of its attacks and moves plays, as on the leader
        if(moveSeq != p.moveSeq)
        {
            p.moveSeq = moveSeq;
            if(p.alive)
            {
                played = false;
                if(moveAnimText != "")
                {
                    played = SlotMove(p, moveAnimText, moveAt, moveKind);
                }
                if(!played && moveKind != "")
                {
                    PlayMove(p, moveKind, moveParam, attackTarget);
                }
                else if(!played && IsNameValid(moveAnim))
                {
                    PlayMoveAnim(p, moveAnim);
                }
            }
        }

        if(p.lastTargetAt > 0 && now - p.lastTargetAt > 0.02)
        {
            step = VecDistance2D(pos, p.target);
            if(step > 3.0)
            {
                // a leap or a teleport: no direction to carry on in, and no speed either - taken for one it
                // would let the copy cross the ground as fast as the jump did
                p.targetVel = Vector(0, 0, 0);
            }
            else
            {
                p.targetSpeed = 0.5 * p.targetSpeed + 0.5 * step / (now - p.lastTargetAt);
                fresh = (pos - p.target) * (1.0 / (now - p.lastTargetAt));
                if(VecLength2D(fresh) > 0.5 && VecLength2D(p.targetVel) > 0.5)
                {
                    p.velAgree = p.velAgree * 0.7
                        + ClampF(VecDot2D(VecNormalize2D(fresh), VecNormalize2D(p.targetVel)), 0, 1) * 0.3;
                }
                p.targetVel = p.targetVel * 0.8 + fresh * 0.2;
            }
        }
        p.lastTargetAt = now;
        p.target = pos;
        p.yaw = yaw;
        // after a local hit the leader's health arrives a moment later; don't flash back up meanwhile
        if(now >= p.predictUntil || hp < p.hp)
        {
            p.hp = hp;
        }

        if(!alive && p.alive)
        {
            KillPuppet(p);
        }
    }

    private function FindTwin(tpl : string, pos : Vector) : CNewNPC
    {
        var entities : array<CGameplayEntity>;
        var npc, best : CNewNPC;
        var dist, bestDist : float;
        var i : int;

        bestDist = 10.0;
        FindGameplayEntitiesInSphere(entities, pos, 10.0, 32, '', FLAG_OnlyAliveActors, thePlayer);
        for(i = 0; i < entities.Size(); i += 1)
        {
            npc = (CNewNPC)entities[i];
            if(!npc || npc.HasTag('MPEntity') || IsPuppet(npc) || npc.GetReadableName() != tpl)
            {
                continue;
            }
            dist = VecDistance(npc.GetWorldPosition(), pos);
            if(dist < bestDist)
            {
                bestDist = dist;
                best = npc;
            }
        }

        if(best)
        {
            Unsuppress(best);
        }
        return best;
    }

    private function SpawnPuppet(tpl : string, app : string, pos : Vector, yaw : float) : CNewNPC
    {
        var template : CEntityTemplate;
        var ent : CEntity;
        var npc : CNewNPC;
        var rot : EulerAngles;

        template = (CEntityTemplate)LoadResource(tpl, true);
        if(!template)
        {
            spawnFailures += 1;
            lastError = "no template '" + tpl + "'";
            return NULL;
        }

        rot.Yaw = yaw;
        ent = theGame.CreateEntity(template, pos, rot, true, false, false, PM_DontPersist);
        npc = (CNewNPC)ent;
        if(!npc)
        {
            if(ent)
            {
                ent.Destroy();
            }
            spawnFailures += 1;
            lastError = "'" + tpl + "' did not spawn an NPC";
            return NULL;
        }

        if(app != "")
        {
            npc.ApplyAppearance(app);
        }
        puppetsSpawned += 1;
        return npc;
    }

    private function MakePuppet(npc : CNewNPC, netId : int, spawned : bool) : r_CoopPuppet
    {
        var p : r_CoopPuppet;

        p = new r_CoopPuppet in this;
        p.npc = npc;
        p.netId = netId;
        p.spawned = spawned;
        p.alive = true;
        p.hp = npc.GetHealthPercents();
        p.target = npc.GetWorldPosition();
        p.yaw = npc.GetHeading();
        p.aiId = ForceIdle(npc);
        p.attackRunningSince = -1;
        // a finisher would kill it here, outside the leader's say ('DisableFinishers' blocks the killing-blow
        // finisher, 'DisableFinisher' the one on a living target)
        BlockFinisher(p, 'DisableFinishers');
        BlockFinisher(p, 'DisableFinisher');
        puppets.PushBack(p);
        return p;
    }

    // Replays another player's hit on a puppet through the damage manager with a negligible damage, so the
    // vanilla reaction path runs (the leader's health is restored right after).
    // The forced idle tree swallows hit reactions; lift it briefly so the monster's own AI plays one. Its
    // attacks in that time do no damage here (OnBeforeDamage drops a puppet's own damage).
    private function OpenReactionWindow(p : r_CoopPuppet)
    {
        if(p.aiId != 0)
        {
            p.npc.CancelAIBehavior(p.aiId);
            p.aiId = 0;
        }
        p.reactUntil = WO_Now() + 0.8;
    }

    private function MirrorHit(p : r_CoopPuppet, hitBy : string, hitReaction : int)
    {
        var action : W3DamageAction;

        OpenReactionWindow(p);
        p.hitMirroredAt = WO_Now();
        LogSync("MH", p.netId, p.attackSeq, IntToString(hitReaction));
        // a hit that dealt damage got through a move (a dodged or parried one deals none): a move on its slot (a taunt,
        // a strafe) stops for its hit reaction
        if(p.slotMoveAt > p.slotAttackAt && p.hitMirroredAt - p.slotMoveAt < 3.0)
        {
            StopSlotAttack(p);
        }

        action = new W3DamageAction in theGame.damageMgr;
        action.Initialize(GhostOf(hitBy), p.npc, theGame, "W3CoopHitFx", (EHitReactionType)hitReaction, CPS_Undefined, true, false, false, false);
        action.AddDamage(theGame.params.DAMAGE_NAME_DIRECT, COOP_FX_DAMAGE());
        action.SetCannotReturnDamage(true);
        applyingHostState = true;
        theGame.damageMgr.ProcessAction(action);
        applyingHostState = false;
        delete action;
        hitReactionsMirrored += 1;
    }

    private function BlockFinisher(p : r_CoopPuppet, ability : name)
    {
        if(!p.npc.HasAbility(ability))
        {
            p.npc.AddAbility(ability, false);
            p.addedNoFinishers.PushBack(ability);
        }
    }

    // The puppet's own AI attacks the player the leader's monster attacks (this game's Geralt, or that player's character
    // here): its idle tree is off for the attack and it notices that player. A plain swing's exact animation plays on its
    // slot at once (SlotAttack); a spell or special attack is its own AI's same task. A puppet's own hits do no damage
    // (OnBeforeDamage).
    private function PlayAttack(p : r_CoopPuppet, task : string, anim : string, target : string, graph : string)
    {
        var now : float;

        now = WO_Now();
        if(p.graphPending != "" || (p.graphAt > 0 && !p.graphEnded))
        {
            EndGraphAttack(p, -1);
        }
        p.attackPlayedAt = now;
        p.attackFrom = now;
        LogSync("R", p.netId, p.attackSeq, task);
        p.attackTask = task;
        p.attackAnimText = anim;
        p.attackTaskTaken = false;
        p.attackCut = false;
        p.puppetAnimText = "";
        p.animsCompared = false;
        // a spell or special attack is its own AI's: a swing still on its slot would hide it (and its animation's
        // events, which spawn the spell)
        if(task != "" && !CoopSlotSwing(task))
        {
            StopSlotAttack(p);
        }
        // a move waiting or under way comes first, as on the leader (a parry, then the counter-attack): the attack
        // follows once the move is over (EndMove), and the target switches only then
        if(p.moveKind != "" && now < p.moveUntil)
        {
            p.attackFrom = p.moveUntil;
        }
        if(FreeToAct(p, target, p.attackFrom - now + 2.5, p.attackFrom == now))
        {
            p.slotAnimAt = p.attackFrom;  // it stands for the attack (a lunge read as a run would break it off)
            attacksPlayed += 1;
            if(graph == "" || p.attackFrom > now || !GraphAttack(p, graph))
            {
                SlotAttack(p, false);
            }
        }
    }

    // The leader's monster's 3-state attack (a fugas' vomit: start, loop, end) raised on the puppet's graph as its task
    // does, so the same graph plays the same animations (none of the fugas' is named before its end); its end phase
    // follows the leader's (EndGraphAttack). A swing still on its slot is stopped first, and the event waits 0.1 s
    // (raised in the same frame, the puppet kept the swing's pose throughout). False if the graph refused it: then its
    // slot plays what gets named.
    private function GraphAttack(p : r_CoopPuppet, graph : string) : bool
    {
        p.graphPending = "";
        if(StopSlotAttack(p))
        {
            p.graphPending = graph;
            p.graphDueAt = WO_Now() + 0.1;
            return true;
        }
        return RaiseGraph(p, graph);
    }

    private function RaiseGraph(p : r_CoopPuppet, graph : string) : bool
    {
        var eventName : name;
        var how : string;
        var raised : bool;

        eventName = WO_ToName(StrBeforeFirst(graph, ":"));
        p.npc.SetBehaviorVariable('AttackEnd', 0);
        p.npc.SetBehaviorVariable('AttackType', StringToInt(StrBeforeFirst(StrAfterFirst(graph, ":"), ":"), 0), true);
        // a copy's graph check refuses it (also 0.3 s on), yet raised unchecked the graph plays it: the copy's pose
        // follows the leader's monster's
        how = "/checked";
        raised = p.npc.RaiseForceEvent(eventName);
        if(!raised)
        {
            how = "/unchecked";
            raised = p.npc.RaiseForceEventWithoutTestCheck(eventName);
        }
        if(!raised)
        {
            graphAttacksRefused += 1;
            LogSync("MGX", p.netId, p.attackSeq, graph + "/" + NameToString(p.npc.GetBehaviorGraphInstanceName()));
            return false;
        }
        p.graphAt = WO_Now();
        p.graphEnded = false;
        p.graphPoses = 0;
        graphAttacksPlayed += 1;
        LogSync("MG", p.netId, p.attackSeq, graph + how);
        return true;
    }

    // its graph plays the current mirrored attack (or is about to)
    private function GraphPlays(p : r_CoopPuppet) : bool
    {
        return p.graphPending != "" || (p.graphAt > 0 && p.graphAt >= p.attackPlayedAt);
    }

    // ...or its end phase still plays
    private function GraphOnGoing(p : r_CoopPuppet) : bool
    {
        return GraphPlays(p) && (!p.graphEnded || WO_Now() - p.graphEndedAt < 2.5);
    }

    // its end phase (with the leader's end attack type, unless -1), as the task's own end sets it
    private function EndGraphAttack(p : r_CoopPuppet, type : int)
    {
        if(p.graphPending != "")
        {
            p.graphPending = "";  // not raised yet
            return;
        }
        if(type >= 0)
        {
            p.npc.SetBehaviorVariable('AttackType', type, true);
        }
        p.npc.SetBehaviorVariable('AttackEnd', 1);
        p.graphEnded = true;
        p.graphEndedAt = WO_Now();
        graphEndsPlayed += 1;
        LogSync("MGE", p.netId, p.attackSeq, IntToString(type));
    }

    // The leader's monster's exact attack animation, played straight on the puppet's graph slot as soon as it
    // arrives: its own AI would take a while to pick an attack, and a swing's variant at random. Only for plain swings
    // and attacks without a task (a spell's effect comes from its task), and not behind a move. `nextPart`: a later
    // animation of the same attack, after one already on the slot.
    private function SlotAttack(p : r_CoopPuppet, nextPart : bool)
    {
        var settings : SAnimatedComponentSlotAnimationSettings;
        var comp : CAnimatedComponent;
        var now : float;
        var playing, started : bool;

        now = WO_Now();
        if(GraphPlays(p))
        {
            return;  // its graph plays this attack (GraphAttack)
        }
        if(nextPart && (p.slotAttackAt < p.attackPlayedAt || now - p.slotAttackAt > 4.0))
        {
            return;
        }
        // (an older leader names it only at its hit window: by then the puppet may have started its own swing)
        if(!nextPart && (!slotAttacks || p.attackAnimText == "" || p.slotAttackAt >= p.attackPlayedAt || now - p.attackPlayedAt > 3.0
            || p.attackFrom > now || p.attackTaskTaken || (p.attackTask != "" && !CoopSlotSwing(p.attackTask))))
        {
            return;
        }
        comp = p.npc.GetRootAnimatedComponent();
        // a swing more than 1.6 s along (named only at a giant's late hit window) is mostly over
        if(!comp || slotless.Contains(p.npc.GetReadableName()) || p.attackAnimAt + now - p.attackAnimGotAt > 1.6)
        {
            return;
        }
        settings.blendIn = 0.1;
        settings.blendOut = 0.2;
        lastSlotState = p.npc.GetBehaviorGraphInstanceName();
        // already on the slot (a counter-attack came as a move first, then as an attack at its hit window): it goes on
        playing = p.slotAnim == p.attackAnimText && now - p.slotAnimStartAt < 1.5;
        if(!playing)
        {
            started = comp.PlaySlotAnimationAsync(WO_ToName(CoopAnimOf(p.attackAnimText)), attackSlot, settings);
        }
        if(playing || started)
        {
            if(started)
            {
                p.slotAnim = p.attackAnimText;
                p.slotAnimStartAt = now;
                CatchUp(p, comp, p.attackAnimAt + 0.03 + now - p.attackAnimGotAt);
            }
            p.slotAttackAt = now;
            // (one already going may have passed its hit window before it came as an attack: not checked)
            p.slotChecked = !started;
            slotAttacksPlayed += 1;
            LogSync("MS", p.netId, p.attackSeq, p.attackAnimText);
        }
        else
        {
            p.slotRefusedAt = now;
            slotAttacksRefused += 1;
            LogSync("MX", p.netId, p.attackSeq, p.attackAnimText);
        }
    }

    // Lifts the puppet's idle tree for `seconds` with the player `target` (a username) as its combat target, so its own
    // AI acts on that player. False if that player's character isn't here (or the monster isn't after a player yet).
    // Switching its target (`retarget`) restarts its combat tree, which delays or breaks off a move.
    private function FreeToAct(p : r_CoopPuppet, target : string, seconds : float, retarget : bool) : bool
    {
        var actor : CActor;

        if(target == theGame.r_getMultiplayerClient().getUsername())
        {
            actor = thePlayer;
        }
        else
        {
            actor = GhostOf(target);
        }
        if(!actor)
        {
            return false;
        }
        if(p.aiId != 0)
        {
            p.npc.CancelAIBehavior(p.aiId);
            p.aiId = 0;
        }
        if(p.animAiId != 0)
        {
            p.npc.CancelAIBehavior(p.animAiId);
            p.animAiId = 0;
        }
        p.reactUntil = MaxF(p.reactUntil, WO_Now() + seconds);
        p.attackActor = actor;
        p.npc.SetAttitude(actor, AIA_Hostile);
        p.npc.NoticeActor(actor);
        if(retarget)
        {
            AimPuppet(p, actor);
        }
        return true;
    }

    // Its AI keeps the first hostile it noticed (often this player): its combat target selection is told to take
    // `actor` ('ForceTarget', as quests do). Forgetting the others instead restarted its combat tree each time, which
    // broke attacks and spells off.
    private function AimPuppet(p : r_CoopPuppet, actor : CActor)
    {
        p.aimedAt = WO_Now();
        if(p.npc.GetTarget() == actor)
        {
            return;
        }
        p.npc.SignalGameplayEventParamObject('ForceTarget', actor);
        if(p.moveKind != "")
        {
            p.moveRetargets += 1;
        }
    }

    // The leader's monster fired a projectile (in the last 1.5 s): a harmless copy flies from this world's puppet
    // (the hit itself arrives as a hurt, and a puppet's own damage is dropped anyway).
    private function ApplyProjectile(netId : int, seq : int, tpl : string, from : Vector, to : Vector, angle : float, speed : float,
        range : float)
    {
        var p : r_CoopPuppet;
        var template : CEntityTemplate;
        var proj : W3AdvancedProjectile;

        p = FindPuppet(netId);
        if(!p || seq == p.projSeq)
        {
            return;
        }
        p.projSeq = seq;
        if(!p.alive)
        {
            return;
        }
        template = (CEntityTemplate)LoadResource(tpl, true);
        if(template)
        {
            proj = (W3AdvancedProjectile)theGame.CreateEntity(template, from, VecToRotation(to - from));
        }
        if(!proj)
        {
            projectileFailures += 1;
            lastError = "projectile '" + tpl + "' could not be fired";
            return;
        }
        proj.Init(p.npc);
        proj.projDMG = 0;
        proj.projSilverDMG = 0;
        proj.projEfect = EET_Undefined;
        firingProjectileCopy = true;
        proj.ShootProjectileAtPosition(angle, speed, to, range);
        firingProjectileCopy = false;
        projectilesFired += 1;
    }

    // The leader's monster's script effects playing now ("a,b", see PollFx): the puppet plays them too, again when one
    // ended here first (a fugas replays its vomit every 0.25 s), and stops those the leader's stopped. "!hidden": it
    // is invisible meanwhile.
    private function ApplyFx(netId : int, text : string)
    {
        var p : r_CoopPuppet;
        var listed : array<name>;
        var effects : array<int>;
        var lengths : array<float>;
        var piece : string;
        var fx : name;
        var hide : bool;
        var i : int;

        p = FindPuppet(netId);
        // (with a leader that lists its effects, an empty list still counts: this world's own effects on the puppet go)
        if(!p || (text == "" && p.fxPlaying.Size() == 0 && !p.hidden && p.effectsShown.Size() == 0 && !leaderListsEffects))
        {
            return;
        }
        while(text != "" && p.alive)
        {
            piece = text;
            text = "";
            if(StrFindFirst(piece, ",") >= 0)
            {
                text = StrAfterFirst(piece, ",");
                piece = StrBeforeFirst(piece, ",");
            }
            if(piece == "!hidden")
            {
                hide = true;
            }
            else if(StrBeginsWith(piece, "!e"))
            {
                piece = StrAfterFirst(piece, "!e");
                effects.PushBack(StringToInt(StrBeforeFirst(piece, ":"), 0));
                lengths.PushBack(StringToFloat(StrAfterFirst(piece, ":"), 0));
            }
            else
            {
                listed.PushBack(WO_ToName(piece));
            }
        }
        ApplyShownEffects(p, effects, lengths);
        if(hide != p.hidden)
        {
            p.hidden = hide;
            p.npc.SetVisibility(!hide);
            if(hide)
            {
                LogSync("MF", p.netId, p.attackSeq, "!hidden");
            }
            else
            {
                // (how far from the leader's monster it reappears)
                LogSync("MF", p.netId, p.attackSeq, "!shown/" + FloatToStringPrec(VecDistance(p.npc.GetWorldPosition(), p.target), 2));
            }
        }
        for(i = p.fxPlaying.Size() - 1; i >= 0; i -= 1)
        {
            if(!listed.Contains(p.fxPlaying[i]))
            {
                p.npc.StopEffect(p.fxPlaying[i]);
                p.fxPlaying.Erase(i);
            }
        }
        for(i = 0; i < listed.Size(); i += 1)
        {
            fx = listed[i];
            if(!p.fxPlaying.Contains(fx))
            {
                p.fxPlaying.PushBack(fx);
                fxMirrored += 1;
                LogSync("MF", p.netId, p.attackSeq, NameToString(fx));
            }
            if(!p.npc.IsEffectActive(fx))
            {
                p.npc.PlayEffect(fx);
            }
        }
    }

    // The leader's monster's status effects that show (ShownEffects): the puppet gets each while it lasts there, as long
    // as there (a knockdown ends as it would), and loses it when it ended there (as when it runs out: a knockdown's
    // animation finishes). One this player's own hit put on it stays as it is. Their damage over time is dropped here
    // like any not this player's (OnTakeDamage).
    private function ApplyShownEffects(p : r_CoopPuppet, effects : array<int>, lengths : array<float>)
    {
        var params : SCustomEffectParams;
        var buffs : array<CBaseGameplayEffect>;
        var i : int;

        // the leader's world decides: one of this world's own (this player's Axii) the leader's monster doesn't have,
        // resisted or already ended there (a hit ends Axii's confusion), goes once the leader had time to list it
        if(leaderListsEffects)
        {
            buffs = p.npc.GetBuffs();
            for(i = 0; i < buffs.Size(); i += 1)
            {
                // the wait is for the leader to have had time to list the effect: at 30 snapshots a second that
                // is a third of a second, not the whole second it used to take
                if(buffs[i] && CoopShowsEffect(buffs[i].GetEffectType()) && buffs[i].GetSourceName() != "W3CoopShown"
                    && buffs[i].GetTimeActive() > MaxF(0.3, snapPeriod * 6.0) && !effects.Contains((int)buffs[i].GetEffectType()))
                {
                    p.npc.RemoveEffect(buffs[i], false);
                    localEffectsDropped += 1;
                }
            }
        }

        for(i = p.effectsShown.Size() - 1; i >= 0; i -= 1)
        {
            if(!effects.Contains(p.effectsShown[i]))
            {
                p.npc.RemoveBuff((EEffectType)p.effectsShown[i], false, "W3CoopShown");
                LogSync("ME", p.netId, p.attackSeq, "-" + p.effectsShown[i]);
                p.effectsShown.Erase(i);
                effectsMirrorEnded += 1;
            }
        }
        for(i = 0; i < effects.Size(); i += 1)
        {
            if(p.effectsShown.Contains(effects[i]))
            {
                continue;
            }
            p.effectsShown.PushBack(effects[i]);
            effectsMirrored += 1;
            if(!p.npc.HasBuff((EEffectType)effects[i]))
            {
                if(IsCriticalEffectType((EEffectType)effects[i]))
                {
                    StopSlotAttack(p);  // a swing on its slot would hide its animation
                }
                params.effectType = (EEffectType)effects[i];
                params.creator = p.npc;
                params.sourceName = "W3CoopShown";
                params.duration = lengths[i] + 1;
                if(lengths[i] < 0)
                {
                    params.duration = 30;
                }
                p.npc.AddEffectCustom(params);
            }
            if(p.npc.HasBuff((EEffectType)effects[i]))
            {
                effectsMirrorHeld += 1;
                LogSync("ME", p.netId, p.attackSeq, IntToString(effects[i]));
            }
            else
            {
                LogSync("ME", p.netId, p.attackSeq, "!" + effects[i]);
            }
        }
    }

    // A dodge, taunt or jump-back of the leader's monster: as for attacks, the puppet's own AI makes it, facing the same
    // player. The dodge warning repeats from 0.45 s on (once the combat tree runs) until a dodge animation starts
    // (OnPuppetMoveAnim). Where the move is a scripted task (CBTTaskDodge and the like), that task is the only one of
    // them the puppet may start, and a dodge skips its chance and checks (the wraps at the end of this file).
    private function PlayMove(p : r_CoopPuppet, kind : string, param : int, target : string)
    {
        var now, window : float;

        now = WO_Now();
        StopSlotAttack(p);  // a swing still on its slot would hide the move
        if(p.moveKind != "" && !p.moveStarted)
        {
            puppetMovesMissed += 1;
            TraceMove(p, "replaced");
        }
        else if(p.moveKind != "")
        {
            TraceMove(p, "started,replaced");
        }
        // a combat tree takes its time to come to a taunt
        window = 1.5;
        if(kind == "taunt")
        {
            window = 2.5;
        }
        if(!FreeToAct(p, target, window + 0.2, false))
        {
            p.moveKind = "";
            return;
        }
        if(kind == "dodge")
        {
            dodgesMirrored += 1;
        }
        else if(kind == "taunt")
        {
            tauntsMirrored += 1;
        }
        else if(kind == "parry")
        {
            parriesMirrored += 1;
        }
        p.moveKind = kind;
        p.moveParam = param;
        p.movePlayedAt = now;
        p.moveUntil = now + window;
        p.moveStarted = false;
        p.moveAnimated = false;
        p.moveSignals = 0;
        p.moveAccepted = 0;
        p.moveActivatedAt = -1;
        p.moveAnimAt = -1;
        p.moveRetargets = 0;
        p.slotAnimAt = now;
        if((kind == "dodge" || kind == "jumpback") && param >= 0)
        {
            p.npc.SetBehaviorVariable('DodgeDirection', param);
        }
        movesPlayed += 1;
    }

    // whether the puppet `npc` is to make (`toStart`: still to start, its animation not seen yet and not under way) a
    // mirrored move of this kind now; its tasks ask (CoopIsPuppet and the task wraps below)
    public function PuppetMovePending(npc : CNewNPC, kind : string, toStart : bool) : bool
    {
        var p : r_CoopPuppet;

        p = FindPuppetByNpc(npc);
        if(!p || (toStart && (p.moveAnimated || npc.IsCurrentlyDodging())))
        {
            return false;
        }
        return p.moveKind == kind && WO_Now() < p.moveUntil;
    }

    public function PuppetMoveParam(npc : CNewNPC) : int
    {
        var p : r_CoopPuppet;

        p = FindPuppetByNpc(npc);
        if(!p)
        {
            return -1;
        }
        return p.moveParam;
    }

    // member: another player's character swinging here warns no one (the puppets dodge or parry when the leader's
    // monster does); this player's own swings still do, so a puppet can dodge this player's blade here
    public function MutesSwingsOf(attacker : CActor) : bool
    {
        return GetRole() == 2 && puppets.Size() > 0 && attacker != thePlayer && UserOf(attacker) != "";
    }

    // a move is over: an attack of the leader's monster that came meanwhile follows now, at its player
    // how long a mirrored attack's window is open: 2.5 s until the puppet starts an attack (a golem's tree asks for
    // one only now and then), then 1.1 s (long enough to start an attack, short enough not to start a second)
    private function AttackWindow(p : r_CoopPuppet) : float
    {
        if(p.attackTaskTaken)
        {
            return 1.1;
        }
        return 2.5;
    }

    private function EndMove(p : r_CoopPuppet, now : float)
    {
        if(p.attackPlayedAt <= p.movePlayedAt || now - p.attackPlayedAt > 3.0)
        {
            return;
        }
        p.attackFrom = now;
        p.slotAnimAt = now;
        p.reactUntil = MaxF(p.reactUntil, now + 2.5);
        if(p.attackActor)
        {
            p.npc.NoticeActor(p.attackActor);
            AimPuppet(p, p.attackActor);
        }
    }

    // A puppet's attack tasks may start only during a mirrored attack, and not while a mirrored move waits or is under
    // way: the leader's monster's own attack task (the same spell or sign; for a plain swing any plain swing), or after
    // 0.6 s a plain swing (the same can be out of reach for it) - never a spell or special attack the leader's monster
    // didn't make. It never summons: what the leader's monster summons is shared.
    public function PuppetAttackAllowed(task : CBTTaskAttack) : bool
    {
        var p : r_CoopPuppet;
        var now : float;
        var offered : string;
        var plain : bool;

        p = FindPuppetByNpc(task.GetNPC());
        if(!p)
        {
            return true;
        }
        if((CBTTaskSummonCreatures)task || (CBTTaskSummonCreaturesWithLevel)task)
        {
            return false;
        }
        now = WO_Now();
        // diagnostics while a mirrored attack is due: asked at all, held by a move, another task early
        if(now >= p.attackPlayedAt && now - p.attackFrom < 1.1)
        {
            gateAsked += 1;
        }
        if(p.moveKind != "" && now < p.moveUntil)
        {
            if(now >= p.attackPlayedAt && now - p.attackFrom < 1.1)
            {
                gateHeldByMove += 1;
            }
            return false;
        }
        if(now < p.attackFrom || now - p.attackFrom >= AttackWindow(p))
        {
            return false;
        }
        if(p.slotAttackAt >= p.attackPlayedAt || GraphPlays(p) || p.attackCut)
        {
            return false;
        }
        // the leader's plain swing (or attack without a task) plays on the slot once named (at its first animation event,
        // for some only at its hit window): its own swing never stands in, unless the slot refused it or the leader is
        // an older one that doesn't name them (then after 0.7 s)
        if(slotAttacks && (leaderNamesAnims || now - p.attackPlayedAt < 0.7) && p.slotRefusedAt < p.attackPlayedAt
            && !slotless.Contains(p.npc.GetReadableName()) && (p.attackTask == "" || CoopSlotSwing(p.attackTask)))
        {
            return false;
        }
        offered = task.CoopAttackId();
        plain = StrBeforeFirst(offered, ":") == "CBTTaskAttack";
        // no plain swing standing in once the leader's animation for it came to the slot as moves (Shaelmaar's digging
        // around its tornado)
        if(plain && offered != p.attackTask && p.slotMoveAt >= p.attackPlayedAt)
        {
            gateHeldByMove += 1;
            return false;
        }
        if(p.attackTask == "" || offered == p.attackTask || (plain && (now - p.attackFrom >= 0.6
            || StrBeforeFirst(p.attackTask, ":") == "CBTTaskAttack")))
        {
            return true;
        }
        gateOtherTask += 1;
        lastGateDenied = p.attackTask + "/" + task.CoopAttackId();
        return false;
    }

    // The leader's monster's attack was cut short (a hit ended it), the puppet died, or it is to make a move or spell
    // of its own AI: its slot animation stops (playing no animation on the slot ends the one there), so its own hit
    // reaction, death, move or spell shows.
    private function StopSlotAttack(p : r_CoopPuppet) : bool
    {
        EndCatchUp(p);
        if(MaxF(p.slotAttackAt, p.slotMoveAt) <= 0 || WO_Now() - MaxF(p.slotAttackAt, p.slotMoveAt) > 4.0
            || !p.npc.GetRootAnimatedComponent())
        {
            return false;
        }
        p.npc.GetRootAnimatedComponent().PlaySlotAnimationAsync('', attackSlot);
        LogSync("MK", p.netId, p.attackSeq, "-");
        return true;
    }

    // A slot attack named late (at its hit window: some animations have no event before it) starts that far behind
    // the leader's: it plays faster (at most twice as fast) until it has caught up, so the hit lands closer to the
    // leader's. `behind`: seconds (the transfer counted as 30 ms).
    private function CatchUp(p : r_CoopPuppet, comp : CAnimatedComponent, behind : float)
    {
        var speed : float;

        EndCatchUp(p);
        if(behind < 0.08)
        {
            return;
        }
        speed = MinF(2.0, 1 + behind / 0.3);
        p.catchUpId = comp.SetAnimationSpeedMultiplier(speed);
        p.catchUpUntil = WO_Now() + behind / (speed - 1);
        slotCatchUps += 1;
        LogSync("MC", p.netId, p.attackSeq, FloatToStringPrec(behind, 2));
    }

    private function EndCatchUp(p : r_CoopPuppet)
    {
        if(p.catchUpUntil > 0 && p.npc.GetRootAnimatedComponent())
        {
            p.npc.GetRootAnimatedComponent().ResetAnimationSpeedMultiplier(p.catchUpId);
        }
        p.catchUpUntil = 0;
    }

    // A slot attack shows its hit window soon (its animation's own events). None in 2.5 s (unless a hit cut it short or
    // another attack followed): its graph may lack the slot, and after two misses in a row that monster's puppets swing
    // with their own AI again (gated as before).
    private function SlotAttackCheck(p : r_CoopPuppet, now : float)
    {
        var key : string;

        if(p.slotChecked || p.slotAttackAt < p.attackPlayedAt || p.attackCut || now - p.slotAttackAt < 2.5)
        {
            return;
        }
        p.slotChecked = true;
        // only swings have a hit window for sure (a spit or a pull has none)
        if(p.attackTask != "" && StrBeforeFirst(p.attackTask, ":") != "CBTTaskAttack"
            && StrBeforeFirst(p.attackTask, ":") != "CBTTaskTrollAttack")
        {
            return;
        }
        key = p.npc.GetReadableName();
        if(p.puppetAnimText == p.attackAnimText)
        {
            slotMissedOnce.Remove(key);
            return;
        }
        if(p.hitMirroredAt >= p.slotAttackAt)
        {
            return;
        }
        slotAttacksMissed += 1;
        LogSync("MM", p.netId, p.attackSeq, p.attackAnimText);
        if(slotMissedOnce.Contains(key))
        {
            slotless.PushBack(key);
        }
        else
        {
            slotMissedOnce.PushBack(key);
        }
    }

    // Some swings have no event before their hit window (a bear's bite hits at 0.6 s). An attack not yet named is
    // looked at 0.12, 0.2 and 0.3 s after its task started: its bones (model space) against each swing its monster type
    // made before (PoseScore).
    private function PoseChecks(now : float)
    {
        var e : r_CoopHostEnemy;
        var toModel : Matrix;
        var i, b : int;
        var due : float;

        for(i = 0; i < hostEnemies.Size(); i += 1)
        {
            e = hostEnemies[i];
            due = 0.12;
            if(e.poseChecks == 1)
            {
                due = 0.2;
            }
            else if(e.poseChecks == 2)
            {
                due = 0.3;
            }
            if(e.poseChecks >= 3 || IsNameValid(e.attackAnim) || e.attackTask == "" || now - e.attackTaskAt < due
                || now - e.attackTaskAt > 0.6)
            {
                continue;
            }
            e.poseChecks += 1;
            e.poseSnapTime = now - e.attackTaskAt;
            e.poseSnap.Clear();
            toModel = MatrixGetInverted(e.npc.GetLocalToWorld());
            for(b = 1; b < 31; b += 2)
            {
                e.poseSnap.PushBack(VecTransform(toModel, MatrixGetTranslation(e.npc.GetBoneWorldMatrixByIndex(b))));
            }
            PoseScore(e);
        }
    }

    // the swings each monster type made (their hit windows or events name them)
    private function PoseLearn(e : r_CoopHostEnemy, anim : name)
    {
        var template : string;
        var i : int;

        template = e.npc.GetReadableName();
        for(i = 0; i < poseTemplates.Size(); i += 1)
        {
            if(poseTemplates[i] == template && poseAnims[i] == anim)
            {
                return;
            }
        }
        poseTemplates.PushBack(template);
        poseAnims.PushBack(anim);
    }

    // Each swing this monster type made before against the snapshot (bones about their centre; animation times from 0
    // to 0.4 s past the attack's age: a swing can start well before its task, during refused starts). A clear match
    // names the attack: error under 0.5 (summed over 15 bones, metres) with the next best 2.5 times that, or the next
    // best 4.5 times the best (over 200 test snapshots, no rule-passing wrong one; a wrong one would be put right at
    // the hit window). "LQ checkTime/best/bestError/secondError/candidates".
    private function PoseScore(e : r_CoopHostEnemy)
    {
        var template : string;
        var anims : array<name>;
        var i, k : int;
        var err, best, second, time, bestTime, size : float;
        var bestAnim : name;
        var centre : Vector;

        template = e.npc.GetReadableName();
        for(i = 0; i < poseTemplates.Size(); i += 1)
        {
            if(poseTemplates[i] == template)
            {
                anims.PushBack(poseAnims[i]);
            }
        }
        if(anims.Size() < 2)
        {
            return;
        }
        best = 999999;
        second = 999999;
        for(i = 0; i < anims.Size(); i += 1)
        {
            for(k = 0; 0.1 * k <= e.poseSnapTime + 0.4; k += 1)
            {
                time = 0.1 * k;
                err = PoseError(e, anims[i], time);
                if(err < best)
                {
                    if(anims[i] != bestAnim)
                    {
                        second = best;
                    }
                    best = err;
                    bestAnim = anims[i];
                    bestTime = time;
                }
                else if(err < second && anims[i] != bestAnim)
                {
                    second = err;
                }
            }
        }
        // the monster's size: its bones' distances from their centre, summed (the errors grow with it)
        for(i = 0; i < e.poseSnap.Size(); i += 1)
        {
            centre += e.poseSnap[i];
        }
        centre = centre / (float)e.poseSnap.Size();
        for(i = 0; i < e.poseSnap.Size(); i += 1)
        {
            size += VecDistance(e.poseSnap[i], centre);
        }
        LogSync("LQ", e.netId, e.attackSeq, FloatToStringPrec(e.poseSnapTime, 2) + "/" + NameToString(bestAnim) + "/"
            + FloatToStringPrec(best, 2) + "/" + FloatToStringPrec(second, 2) + "/" + anims.Size() + "/" + FloatToStringPrec(size, 2));
        if(!((best < 0.5 && second >= 2.5 * best) || second >= 4.5 * best) || IsNameValid(e.attackAnim))
        {
            return;
        }
        e.attackAnim = bestAnim;
        e.attackAnimAt = bestTime;
        e.attackNamedAt = WO_Now();
        poseNamed += 1;
        LogSync("LE", e.netId, e.attackSeq, NameToString(bestAnim) + "/pose");
        HostSend();
        nextHostSendAt = WO_Now() + HostInterval();
    }

    // how far the snapshot is from `anim` at `time` (bones about their centre, summed, in metres)
    private function PoseError(e : r_CoopHostEnemy, anim : name, time : float) : float
    {
        var comp : CAnimatedComponent;
        var at, withDelta : Matrix;
        var pose : array<Vector>;
        var centreA, centreB : Vector;
        var i, b : int;
        var err : float;

        comp = e.npc.GetRootAnimatedComponent();
        if(!comp || e.poseSnap.Size() == 0)
        {
            return 999999;
        }
        for(b = 1; b < 31; b += 2)
        {
            comp.GetBoneMatrixMovementModelSpaceInAnimation(b, anim, time, 0, at, withDelta);
            pose.PushBack(MatrixGetTranslation(at));
        }
        for(i = 0; i < pose.Size(); i += 1)
        {
            centreA += pose[i];
            centreB += e.poseSnap[i];
        }
        centreA = centreA / (float)pose.Size();
        centreB = centreB / (float)pose.Size();
        for(i = 0; i < pose.Size(); i += 1)
        {
            err += VecDistance(pose[i] - centreA, e.poseSnap[i] - centreB);
        }
        return err;
    }

    // tests: one attack-sync event; at most 400 kept until the test bot drains them
    public function LogSync(kind : string, netId : int, seq : int, what : string, optional wall : int)
    {
        if(syncLog.Size() >= 400)
        {
            syncLog.Erase(0);
        }
        if(what == "")
        {
            what = "-";
        }
        if(wall == 0)
        {
            wall = WO_ClockMs();
        }
        syncLog.PushBack(kind + " " + netId + " " + seq + " " + what + " " + FloatToStringPrec(WO_Now(), 3)
            + " wall=" + wall);
    }

    // a spell of `npc` spawned its area entity: counted for a shared monster on the leader, a puppet on a member
    // (and on a member, whether the puppet aimed it at the player the leader's monster attacks)
    public function OnSpellSpawn(npc : CNewNPC)
    {
        var p : r_CoopPuppet;

        if(wasHost && FindHostEnemyByNpc(npc))
        {
            spellSpawns += 1;
            return;
        }
        p = FindPuppetByNpc(npc);
        if(!wasHost && p)
        {
            spellSpawns += 1;
            if(p.attackActor && npc.GetTarget() != p.attackActor)
            {
                spellWrongTargets += 1;
            }
        }
    }

    // diagnostics: once both the leader's monster's and the puppet's animation of a mirrored attack are known
    private function CompareAttackAnims(p : r_CoopPuppet)
    {
        if(p.animsCompared || p.attackAnimText == "" || p.puppetAnimText == "")
        {
            return;
        }
        p.animsCompared = true;
        attackAnimsCompared += 1;
        lastAnimPair = p.attackAnimText + "/" + p.puppetAnimText;
        if(p.attackAnimText == p.puppetAnimText)
        {
            puppetSameAnims += 1;
        }
    }

    // the NPC that fired `proj`: its caster, or the monster whose task is spawning it without one (dropped from above)
    private function ShooterOf(proj : W3AdvancedProjectile) : CNewNPC
    {
        if((CNewNPC)proj.caster)
        {
            return (CNewNPC)proj.caster;
        }
        return projectileSpawner;
    }

    // a puppet's plain animation task (a native dodge, a slam: CBTTaskPlayAnimationEventDecorator itself) only while
    // a mirrored move waits or plays (its AI is free while its monster fights)
    public function PuppetPlainMoveAllowed(npc : CNewNPC) : bool
    {
        var p : r_CoopPuppet;

        p = FindPuppetByNpc(npc);
        if(!p || !p.alive)
        {
            // a copy that died plays its own death, like any other monster: that animation is what turns the
            // ragdoll on, and holding it back left the body standing among the corpses
            return true;
        }
        return p.moveKind != "" && WO_Now() < p.moveUntil;
    }

    // member: a puppet's own projectile (its AI fired it) doesn't fly; the leader's monster's comes as a copy
    // (ApplyProjectile)
    public function MutesShot(proj : W3AdvancedProjectile) : bool
    {
        var npc : CNewNPC;

        npc = ShooterOf(proj);
        if(wasHost || firingProjectileCopy || !npc)
        {
            return false;
        }
        return IsPuppet(npc);
    }

    // from an older leader: just the animation
    private function PlayMoveAnim(p : r_CoopPuppet, anim : name)
    {
        if(!SlotMove(p, NameToString(anim), 0, ""))
        {
            movePlayFailures += 1;
            lastError = "move animation '" + NameToString(anim) + "' did not play";
        }
    }

    // The leader's monster's move (a dodge, taunt, jump-back, parry, or another animated move of its tree) with its exact
    // animation on the puppet's slot as soon as it arrives, caught up if it comes late (see SlotAttack); its own AI
    // would make a dodge half a second later, or not at all. Nothing is left for its AI to make (no mirrored move
    // pending), so an attack that follows plays at once. False if the slot refused it (then its AI makes the move).
    private function SlotMove(p : r_CoopPuppet, anim : string, at : float, kind : string) : bool
    {
        var settings : SAnimatedComponentSlotAnimationSettings;
        var comp : CAnimatedComponent;
        var now : float;

        comp = p.npc.GetRootAnimatedComponent();
        if(!slotMoves || !comp || slotless.Contains(p.npc.GetReadableName()))
        {
            return false;
        }
        settings.blendIn = 0.1;
        settings.blendOut = 0.2;
        if(!comp.PlaySlotAnimationAsync(WO_ToName(anim), attackSlot, settings))
        {
            slotMovesRefused += 1;
            LogSync("MVX", p.netId, p.moveSeq, anim);
            return false;
        }
        now = WO_Now();
        if(p.moveKind != "")
        {
            TraceMove(p, "replaced by a slot move");
            p.moveKind = "";
        }
        p.slotAnimAt = now;
        p.slotMoveAt = now;
        p.slotAnim = anim;
        p.slotAnimStartAt = now;
        CatchUp(p, comp, at + 0.03);
        slotMovesPlayed += 1;
        movesPlayed += 1;
        if(kind == "dodge")
        {
            dodgesMirrored += 1;
            slotDodgesParries += 1;
        }
        else if(kind == "taunt")
        {
            tauntsMirrored += 1;
        }
        else if(kind == "parry")
        {
            parriesMirrored += 1;
            slotDodgesParries += 1;
        }
        else if(kind == "")
        {
            movesAnimOnly += 1;
        }
        LogSync("MV", p.netId, p.moveSeq, anim);
        return true;
    }

    // within sharing range of the leader, in the same area
    private function LeaderNear() : bool
    {
        var globals : array<r_RemotePlayer>;
        var i : int;

        globals = theGame.r_getMultiplayerClient().getGlobalPlayers();
        for(i = 0; i < globals.Size(); i += 1)
        {
            if(globals[i] && globals[i].username == leaderName)
            {
                return globals[i].area == WO_CurrentAreaCode()
                    && VecDistance(globals[i].pos, thePlayer.GetWorldPosition()) <= COOP_SHARE_RANGE();
            }
        }
        return false;
    }

    private function ForceIdle(npc : CNewNPC) : int
    {
        var tree : CAIDoNothingAction;

        tree = new CAIDoNothingAction in npc;
        tree.OnCreated();
        return npc.ForceAIBehavior(tree, BTAP_AboveCombat);
    }

    // The leader's own scripts quiet for a second, where they send movement thirty times a second even standing
    // still: a hitch or a loading screen, not its monsters gone. Neither lastUpdate (the server's relays) nor the
    // movement number (the native client's keepalive, once a second) stops for a game that has frozen.
    private function LeaderSilent(now : float) : bool
    {
        var players : array<r_RemotePlayer>;
        var i : int;

        if(leaderName == "")
        {
            return false;
        }
        players = theGame.r_getMultiplayerClient().getPlayers();
        for(i = 0; i < players.Size(); i += 1)
        {
            if(players[i] && players[i].username == leaderName)
            {
                return players[i].liveAt > 0 && now - players[i].liveAt > 1.0;
            }
        }
        return false;
    }

    // the leader is in a scene or its whole game has stopped, so its silence is no sign its monsters are gone
    private function LeaderHeld(now : float) : bool
    {
        return PlayerInScene(leaderName) || LeaderSilent(now);
    }

    private function UpdatePuppets(now : float)
    {
        var p : r_CoopPuppet;
        var graph : string;
        var current : float;
        var i : int;
        var silent : bool;

        silent = puppets.Size() > 0 && LeaderSilent(now);
        if(silent && leaderSilentSince == 0)
        {
            leaderSilentSince = now;
            leaderSilences += 1;
        }
        else if(!silent)
        {
            leaderSilentSince = 0;
        }
        for(i = puppets.Size() - 1; i >= 0; i -= 1)
        {
            p = puppets[i];
            if(!p.npc)
            {
                puppets.Erase(i);
                continue;
            }
            // The leader's game sends nothing while a scene plays there, nor while it stalls (a 6.5 s hitch let a
            // member's copies go and their monsters loose). Hold the copy by stopping its clock,
            // not by skipping the check: skipping it left the copy stale, and it went the instant the scene ended,
            // before the snapshot that says it died could arrive. Capped, so a leader whose scene flag stuck
            // cannot keep its monsters standing here for as long as the party lasts.
            if(PlayerInScene(leaderName) || silent)
            {
                if(p.heldSince == 0)
                {
                    p.heldSince = now;
                }
                if(now - p.heldSince < 30.0)
                {
                    p.seenAt = now;
                }
            }
            else
            {
                p.heldSince = 0;
            }
            // a wound heard for a copy still on its feet: its monster is dead there, so this one comes apart too
            if(p.wound != '' && !p.woundApplied && now - p.woundAt > 1.5)
            {
                FireWound(p);
            }
            if(now - p.seenAt > 5.0)
            {
                puppetsTimedOut += 1;
                LogSync("PT", p.netId, 0, FloatToStringPrec(now - p.seenAt, 1));
                ReleasePuppet(p);  // (a dead one keeps its body, as when the leader drops it)
                puppets.Erase(i);
                continue;
            }
            if(!p.alive)
            {
                // killed here, yet still standing: immortal in this world, or knocked out instead of killed. Its AI
                // was taken away for the mirroring, so it would hold its last pose for good.
                if(p.killedAt > 0)
                {
                    if(now - p.killedAt > 2.0)
                    {
                        if(p.npc.IsAlive())
                        {
                            puppetsFreed += 1;
                            LogSync("PF", p.netId, 0, "");
                            FreeStuckPuppet(p);
                            puppets.Erase(i);
                            continue;
                        }
                        p.killedAt = 0;
                    }
                }
                continue;
            }

            MovePuppet(p);
            DrivePuppetLocomotion(p);
            HearHit(p);
            if(!p.stride)
            {
                p.stride = new r_CoopStride in this;
            }
            p.stride.Update(p.npc, p.targetSpeed > 1.0, now);
            puppetMaxSwing = MaxF(puppetMaxSwing, p.stride.maxSwing);
            strideBone = p.stride.boneLabel + "/" + p.stride.pelvis;

            if(p.npc.IsInHitAnim() && !p.wasInHitAnim)
            {
                hitAnimsSeen += 1;
                LogSync("MR", p.netId, p.hitSeq, "");
            }
            p.wasInHitAnim = p.npc.IsInHitAnim();
            SlotAttackCheck(p, now);
            if(p.graphPending != "" && now >= p.graphDueAt)
            {
                graph = p.graphPending;
                p.graphPending = "";
                if(!RaiseGraph(p, graph))
                {
                    SlotAttack(p, false);
                }
            }
            else if(GraphPlays(p) && p.graphPending == "")
            {
                // tests: its pose, against the leader's monster's (LP)
                if(p.graphPoses < 4 && now - p.graphAt >= 0.5 * (p.graphPoses + 1))
                {
                    p.graphPoses += 1;
                    LogSync("MP", p.netId, p.attackSeq, IntToString(p.graphPoses) + "/" + PoseText(p.npc));
                }
                // (an end lost on the way: a 3-state attack's loop lasts a few seconds)
                if(!p.graphEnded && now - p.graphAt > 12.0)
                {
                    EndGraphAttack(p, -1);
                }
            }
            if(p.catchUpUntil > 0 && now >= p.catchUpUntil)
            {
                EndCatchUp(p);
            }
            if(p.taskPending != "")
            {
                p.taskPendingFrames += 1;
                if(p.taskPendingFrames >= 2 && now - p.taskPendingAt >= 0.05)
                {
                    ConfirmPuppetTask(p);
                }
            }
            if(p.npc.IsCurrentlyDodging() && !p.wasDodging)
            {
                puppetDodgesSeen += 1;
            }
            p.wasDodging = p.npc.IsCurrentlyDodging();

            if(p.moveKind != "" && now >= p.moveUntil)
            {
                if(!p.moveStarted)
                {
                    puppetMovesMissed += 1;
                    TraceMove(p, "missed");
                }
                else
                {
                    TraceMove(p, "started");
                }
                p.moveKind = "";
                EndMove(p, now);
            }
            else if(p.moveKind == "dodge" && !p.moveAnimated && now - p.movePlayedAt >= 0.45)
            {
                // its CBTTaskDodge took the warning (a native dodge shows by its animation instead); a warning while
                // dodging would restart the dodge. Right after the idle tree goes, the task can activate without the
                // animation playing: then, 0.9 s on without it, it is warned again.
                if(p.npc.IsCurrentlyDodging())
                {
                    if(!p.moveStarted)
                    {
                        MoveStarted(p);
                    }
                }
                else if(p.moveActivatedAt < 0 || now - p.movePlayedAt - p.moveActivatedAt > 0.9)
                {
                    p.npc.SignalGameplayEventParamInt('Time2Dodge', (int)EDT_Attack_Light);
                    p.moveSignals += 1;
                }
            }
            else if(p.moveKind == "parry" && !p.moveAnimated && now - p.movePlayedAt >= 0.2)
            {
                // as the game does: the attack warning raises its guard (its parry task), then the blow is parried
                // (as by Npc.OnParry); again 0.5 s on if no parry animation started
                if(!p.npc.CanParryAttack())
                {
                    // by itself its guard came up only after about a second
                    p.npc.RaiseGuard();
                    p.npc.SignalGameplayEventParamInt('ParryStart', 0);
                    p.moveSignals += 1;
                }
                else if(p.moveActivatedAt < 0 || now - p.movePlayedAt - p.moveActivatedAt > 0.5)
                {
                    p.moveActivatedAt = now - p.movePlayedAt;
                    p.npc.SetBehaviorVariable('parryAttackType', (int)PAT_Light);
                    p.npc.SignalGameplayEventParamInt('ParryPerform', 0);
                    p.moveAccepted += 1;
                }
            }

            // an attack of its own AI that started in a window runs to its end (up to 6 s), standing (see MoveStarted)
            if(p.attackRunningSince >= 0 && now - p.attackRunningSince < 6.0)
            {
                p.reactUntil = MaxF(p.reactUntil, now + 0.1);
                p.slotAnimAt = now;
            }
            // while its monster fights (a mirrored attack in the last 6 s) its AI stays free: big monsters (golems,
            // giants) spend a short window turning and stepping into range, and a window's end restarted that every
            // time, so their puppets hardly ever attacked. The gates keep it to the leader's monster's attacks and moves.
            if(puppetAiFree && now - p.attackPlayedAt < 6.0)
            {
                p.reactUntil = MaxF(p.reactUntil, now + 0.1);
            }
            if(p.aiId == 0 && now >= p.reactUntil)
            {
                p.aiId = ForceIdle(p.npc);
            }
            // in a mirrored attack's window, before its attack starts: still at someone else, it is told again (not
            // during a move or an attack: a switch then would break it off)
            else if(p.aiId == 0 && p.moveKind == "" && p.attackRunningSince < 0 && p.attackActor
                && p.npc.GetTarget() != p.attackActor && now - p.aimedAt > 0.5)
            {
                AimPuppet(p, p.attackActor);
            }

            current = p.npc.GetHealthPercents();
            // the second case: the leader's monster is alive on a sliver of health and this copy has run out
            // anyway (its own burning ticked) - a difference under the threshold would have left it at zero
            if(current >= 0 && p.hp > 0 && (AbsF(current - p.hp) > 0.002 || current <= 0.0005))
            {
                applyingHostState = true;
                p.npc.SetHealthPerc(p.hp);
                applyingHostState = false;
            }
        }
    }

    // A hit of this player's on a copy that the base game left silent, because the mirrored animation holds the
    // body that its hit animation (and the sound on it) would have used.
    private function HearHit(p : r_CoopPuppet)
    {
        if(p.hitSoundAt <= 0)
        {
            return;
        }
        if(WO_Now() < p.hitSoundAt)
        {
            return;
        }
        p.hitSoundAt = 0;
        if(p.npc.SoundIsActiveName('cmb_play_hit_light') || p.npc.SoundIsActiveName('cmb_play_hit_heavy'))
        {
            return;  // it was heard
        }
        if(p.npc.IsInHitAnim())
        {
            return;  // the hit animation carries its own sound, as it does on the leader's monster
        }
        if(p.hitSoundHeavy)
        {
            p.npc.SoundEvent("cmb_play_hit_heavy");
        }
        else
        {
            p.npc.SoundEvent("cmb_play_hit_light");
        }
        hitSoundsPlayed += 1;
    }

    // The slide keeps it on the leader's positions; the gameplay move speed and direction make its behavior graph
    // play the matching walk or run (as Witcher Online does for horses).
    private function DrivePuppetLocomotion(p : r_CoopPuppet)
    {
        var agent : CMovingAgentComponent;
        var speed, now : float;

        agent = p.npc.GetMovingAgentComponent();
        now = WO_Now();
        // standing: slow target, a mirrored attack or move playing, or no snapshot lately (stalled link)
        if(!puppetLocomotion || p.targetSpeed < 0.4 || now - p.slotAnimAt < 1.2 || now - p.lastTargetAt > 0.5)
        {
            agent.SetGameplayRelativeMoveSpeed(0);
            p.driveSpeed = 0;
            return;
        }
        speed = 1;
        if(p.targetSpeed > 4.5)
        {
            speed = 3;
        }
        else if(p.targetSpeed > 2.0)
        {
            speed = 2;
        }
        agent.SetGameplayMoveDirection(VecHeading(p.target - p.npc.GetWorldPosition()));
        agent.SetGameplayRelativeMoveSpeed(speed);
        p.driveSpeed = speed;
    }

    // Where to send the copy. The monster is not where this world was told any more: the word took a trip to get
    // here and the slide takes longer still, so the copy carries the monster's velocity on from the position it
    // was given. Standing still, or being placed by an animation, it aims at that position itself. The lead is
    // capped in time and in metres, so a monster that stops is overshot by little and put right by the next word.
    private function PuppetAim(p : r_CoopPuppet, now : float, slide : float) : Vector
    {
        var ahead : float;

        if(!puppetLead || p.targetSpeed < 0.5 || now - p.slotAnimAt < 1.2)
        {
            return p.target;
        }
        // A steady lead, not the staleness of this one position: with jitter that figure jumps about by as much
        // as the gap between snapshots, and the aim jumped with it. Half the (smoothed) gap is the average
        // staleness, and half the measured round trip is the trip itself, capped so an overshoot stays small.
        ahead = ClampF(snapPeriod * 0.5 + MinF(linkRtt * 0.5, pingLead), 0, 0.4);
        ahead = MinF(ahead, leadMetres / MaxF(p.targetSpeed, 0.1));
        // a monster that is turning is not going where it was going: leading one of those only makes it wobble
        return p.target + p.targetVel * (ahead * p.velAgree);
    }

    // As far along the way to `aim` as a run would carry the copy before the next tick. Beyond that it would
    // be seen to appear rather than to travel, which is what the ground between them is for.
    private function WithinReach(p : r_CoopPuppet, here : Vector, aim : Vector) : Vector
    {
        var gap, reach : float;

        gap = VecDistance(here, aim);
        reach = CatchUpSpeed(p) * ClampF(p.stepDt, 0.016, 0.1);
        if(gap <= reach || gap <= 0.001)
        {
            return aim;
        }
        return here + (aim - here) * (reach / gap);
    }

    private function MovePuppet(p : r_CoopPuppet)
    {
        var adjustor : CMovementAdjustor;
        var ticket : SMovementAdjustmentRequestTicket;
        var rot : EulerAngles;
        var here, aim : Vector;
        var dist, slide, now : float;

        now = WO_Now();
        here = p.npc.GetWorldPosition();
        MeasureStep(p, here, now);
        slide = ClampF(snapPeriod * 1.5, 0.05, 0.3);
        aim = PuppetAim(p, now, slide);
        // (an invisible one goes straight there: it reappears where the leader's did. The jump is judged on the
        // position this world was told, never on the aim, so a lead can never teleport anything)
        dist = VecDistance(here, p.target);
        if(dist > 12 || (p.hidden && dist > 1))
        {
            if(!p.hidden)
            {
                puppetsSnapped += 1;   // (a hidden one is meant to appear; this is the one that looks wrong)
            }
            LogSync("PJ", p.netId, 0, FloatToStringPrec(dist, 1) + "/hidden=" + p.hidden);
            rot = p.npc.GetWorldRotation();
            rot.Yaw = p.yaw;
            p.npc.TeleportWithRotation(p.target, rot);
            p.stepAt = 0;   // it was put there: no stride of its own to measure across that
            return;
        }
        if(VecDistance(here, aim) < 0.1 && AbsF(AngleDistance(p.yaw, p.npc.GetHeading())) < 3)
        {
            return;
        }
        // A gap is covered at a speed the monster could have run, not in one go whatever its length. The
        // adjustor does not spread a slide evenly over the time it is given, so the limit has to be the
        // distance itself: no further this tick than a run would carry it, and the rest on the ticks after.
        aim = WithinReach(p, here, aim);

        adjustor = p.npc.GetMovingAgentComponent().GetMovementAdjustor();
        adjustor.Cancel(adjustor.GetRequest('w3coop_puppet'));
        ticket = adjustor.CreateNewRequest('w3coop_puppet');
        adjustor.AdjustmentDuration(ticket, slide);
        adjustor.AdjustLocationVertically(ticket, true);
        adjustor.ScaleAnimationLocationVertically(ticket, true);
        adjustor.RotateTo(ticket, p.yaw);
        adjustor.SlideTo(ticket, aim);
    }

    // How fast a copy may close a gap: above its monster's own speed, so it does catch up, and never so fast
    // that the ground goes by in a blink. A standing monster's copy still corrects briskly.
    private function CatchUpSpeed(p : r_CoopPuppet) : float
    {
        return ClampF(p.targetSpeed * 2.0, 6.0, 14.0);
    }

    // how fast a copy is seen to move in this world, for the tests that judge whether it walks or appears
    private function MeasureStep(p : r_CoopPuppet, here : Vector, now : float)
    {
        var dt, step, speed : float;

        // Shorter than a frame and the engine has not moved the body since the last look: counting that as a
        // speed turns a frame's step into several times the figure. Whole frames only.
        dt = now - p.stepAt;
        if(p.stepAt > 0 && dt > 0.02 && dt < 0.5)
        {
            step = VecDistance(p.stepFrom, here);
            speed = step / dt;
            // An animation of its monster's playing here moves the body itself (an attack lunges), which is the
            // monster's own movement and not this world carrying the copy about. The two are told apart: only
            // being carried can look like a teleport.
            if(now - p.slotAnimAt < 1.2)
            {
                puppetAnimStep = MaxF(puppetAnimStep, speed);
            }
            else if(speed > puppetStep)
            {
                puppetStep = speed;
                if(speed > 8.0)
                {
                    LogSync("PS", p.netId, 0, FloatToStringPrec(step, 2) + "m/" + FloatToStringPrec(dt, 3)
                        + "s=" + FloatToStringPrec(speed, 1) + " off=" + FloatToStringPrec(VecDistance(here, p.target), 2)
                        + " ownSpeed=" + FloatToStringPrec(p.targetSpeed, 1)
                        + " tgtStep=" + FloatToStringPrec(VecDistance(p.stepTarget, p.target), 2)
                        + " move='" + p.moveKind + "' locomotion=" + FloatToStringPrec(p.driveSpeed, 0)
                        + " slotAge=" + FloatToStringPrec(now - p.slotAnimAt, 2));
                }
            }
        }
        if(p.stepAt > 0)
        {
            p.stepDt = dt;   // (after a snap there is no last tick to measure, and the default stands)
        }
        p.stepTarget = p.target;
        p.stepFrom = here;
        p.stepAt = now;
    }

    // Its monster died on the leader, so this copy dies too - and plays its own death doing it, which is what
    // turns the ragdoll on. Everything the mirroring had hold of is let go first.
    private function KillPuppet(p : r_CoopPuppet)
    {
        p.alive = false;
        p.killedAt = WO_Now();
        puppetsKilled += 1;
        StopSlotAttack(p);
        ClearSlotAnim(p);   // whatever is on the slot, the death animation needs the body back
        StopSliding(p);     // ...and the slide that has been holding it upright and facing the leader's way
        if(p.animAiId != 0)
        {
            p.npc.CancelAIBehavior(p.animAiId);
            p.animAiId = 0;
        }
        if(p.aiId != 0)
        {
            p.npc.CancelAIBehavior(p.aiId);
            p.aiId = 0;
        }
        // It came apart in the leader's world, so it comes apart here - and the wound goes on before the kill, as
        // the game's own damage puts one on a victim before it dies. Put on afterwards there is no death animation
        // left for it to join.
        FireWound(p);
        applyingHostState = true;
        // one this player hit dies as its kill (experience as for its own; otherwise only within 20 m, as for anyone's)
        if(p.myHits > 0)
        {
            killsCredited += 1;
            p.npc.Kill('W3Coop', true, thePlayer);
        }
        else
        {
            p.npc.Kill('W3Coop', true);
        }
        applyingHostState = false;
        WatchBody(p);
    }

    // The copy is carried to its monster's position by a movement adjustment made afresh every tick, which also
    // holds its rotation; left running over a death it would pull at the body as it falls.
    private function StopSliding(p : r_CoopPuppet)
    {
        var adjustor : CMovementAdjustor;

        adjustor = p.npc.GetMovingAgentComponent().GetMovementAdjustor();
        if(adjustor)
        {
            adjustor.CancelByName('w3coop_puppet');
        }
    }

    // The slot cleared of whatever is playing on it. StopSlotAttack leaves an old animation alone (it has nothing
    // to stop in the ordinary case), but one still playing over a death holds the body upright.
    private function ClearSlotAnim(p : r_CoopPuppet)
    {
        if(p.npc.GetRootAnimatedComponent())
        {
            p.npc.GetRootAnimatedComponent().PlaySlotAnimationAsync('', attackSlot);
        }
    }

    // A copy that died goes on the watch list: its body has a moment to fall before anyone looks at it.
    private function WatchBody(p : r_CoopPuppet)
    {
        var b : r_CoopBody;

        b = new r_CoopBody in this;
        b.npc = p.npc;
        b.netId = p.netId;
        b.killedAt = WO_Now();
        bodies.PushBack(b);
    }

    // Each body is given 1.2 s to come off its feet by itself; one that has not is put down the game's own way,
    // and one still standing 2.5 s after it died is counted, because that is what a player would be looking at.
    private function WatchBodies(now : float)
    {
        var b : r_CoopBody;
        var i : int;

        for(i = bodies.Size() - 1; i >= 0; i -= 1)
        {
            b = bodies[i];
            if(!b.npc || b.npc.IsAlive())
            {
                bodies.Erase(i);   // gone from this world, or never really died (FreeStuckPuppet has that one)
                continue;
            }
            if(!b.laidDown && now - b.killedAt > 1.2)
            {
                b.laidDown = true;
                LayBodyDown(b.npc, b.netId);
            }
            if(now - b.killedAt > 2.5)
            {
                if(StandsUpright(b.npc) && !b.npc.IsRagdolled())
                {
                    bodiesLeftStanding += 1;
                    LogSync("PU", b.netId, 0, BodyState(b.npc));
                }
                else
                {
                    bodiesSettled += 1;
                }
                bodies.Erase(i);
            }
        }
    }

    // Dead here and still on its feet: whatever the death animation was meant to do, it did not take the body.
    // The game's own way of putting one down, and the only way left once the animation has been missed.
    private function LayBodyDown(npc : CNewNPC, netId : int)
    {
        var mpac : CMovingPhysicalAgentComponent;

        if(!StandsUpright(npc) || npc.IsRagdolled())
        {
            return;
        }
        mpac = (CMovingPhysicalAgentComponent)npc.GetMovingAgentComponent();
        if(!mpac || !mpac.HasRagdoll())
        {
            return;
        }
        puppetsLaidDown += 1;
        // TurnOnRagdoll's own pair, with the event forced: a graph left in some other state refuses the plain one
        npc.SetBehaviorVariable('Ragdoll_Weight', 1.0);
        LogSync("PD", netId, 0, BodyState(npc) + " raised=" + npc.RaiseForceEvent('Ragdoll'));
    }

    // a copy that outlived its death here: a spawned one has nothing left to do in this world, a local twin is
    // this world's own monster again
    private function FreeStuckPuppet(p : r_CoopPuppet)
    {
        if(p.spawned)
        {
            p.npc.Destroy();
            return;
        }
        p.alive = true;
        ReleasePuppet(p);
    }

    // a puppet the leader no longer reports: spawned ones go away, local twins get their own AI back
    private function ReleasePuppet(p : r_CoopPuppet)
    {
        var i : int;

        if(!p.npc || !p.alive)
        {
            return;
        }
        StopSlotAttack(p);
        if(p.graphPending != "" || (p.graphAt > 0 && !p.graphEnded))
        {
            EndGraphAttack(p, -1);  // (a twin's graph would stay in the leader's attack's loop)
        }
        if(p.effectsShown.Size() > 0)
        {
            p.npc.RemoveAllBuffsWithSource("W3CoopShown");
            p.effectsShown.Clear();
        }
        if(p.animAiId != 0)
        {
            p.npc.CancelAIBehavior(p.animAiId);
            p.animAiId = 0;
        }
        if(p.aiId != 0)
        {
            p.npc.CancelAIBehavior(p.aiId);
            p.aiId = 0;
        }
        if(p.spawned)
        {
            p.npc.Destroy();
        }
        else
        {
            if(p.hidden)
            {
                p.npc.SetVisibility(true);
            }
            // a local twin picks its own targets again
            p.npc.SignalGameplayEvent('UnforceTarget');
            for(i = 0; i < p.addedNoFinishers.Size(); i += 1)
            {
                p.npc.RemoveAbility(p.addedNoFinishers[i]);
            }
        }
    }

    public function ReleaseAll()
    {
        var i : int;

        for(i = 0; i < puppets.Size(); i += 1)
        {
            ReleasePuppet(puppets[i]);
        }
        puppets.Clear();
        bodies.Clear();
        delayedHurts.Clear();

        for(i = suppressed.Size() - 1; i >= 0; i -= 1)
        {
            Unsuppress(suppressed[i].npc);
        }
        suppressed.Clear();
        SendEveryoneAway();
        heardPeople.Clear();
        heardSpots.Clear();
    }

    // local hostiles near this member that the leader's world doesn't have: hidden and idle while in the party
    private function SuppressUnmatched()
    {
        var actors : array<CActor>;
        var npc : CNewNPC;
        var s : r_CoopSuppressed;
        var i : int;

        for(i = suppressed.Size() - 1; i >= 0; i -= 1)
        {
            if(!suppressed[i].npc)
            {
                suppressed.Erase(i);
            }
        }

        actors = thePlayer.GetNPCsAndPlayersInRange(30, 48, '', FLAG_Attitude_Hostile + FLAG_OnlyAliveActors + FLAG_ExcludePlayer);
        for(i = 0; i < actors.Size(); i += 1)
        {
            npc = (CNewNPC)actors[i];
            if(!npc || npc.HasTag('MPEntity') || npc.IsHorse() || IsPuppet(npc) || IsSuppressed(npc))
            {
                continue;
            }

            s = new r_CoopSuppressed in this;
            s.npc = npc;
            s.aiId = ForceIdle(npc);
            npc.SetVisibility(false);
            npc.SetGameplayVisibility(false);
            npc.EnableCharacterCollisions(false);
            suppressed.PushBack(s);
        }
    }

    private function IsSuppressed(npc : CNewNPC) : bool
    {
        var i : int;

        for(i = 0; i < suppressed.Size(); i += 1)
        {
            if(suppressed[i].npc == npc)
            {
                return true;
            }
        }
        return false;
    }

    private function Unsuppress(npc : CNewNPC)
    {
        var i : int;

        for(i = suppressed.Size() - 1; i >= 0; i -= 1)
        {
            if(suppressed[i].npc == npc)
            {
                if(npc)
                {
                    npc.CancelAIBehavior(suppressed[i].aiId);
                    npc.SetVisibility(true);
                    npc.SetGameplayVisibility(true);
                    npc.EnableCharacterCollisions(true);
                }
                suppressed.Erase(i);
            }
        }
    }

    private function FindPuppet(netId : int) : r_CoopPuppet
    {
        var i : int;

        for(i = 0; i < puppets.Size(); i += 1)
        {
            if(puppets[i].netId == netId)
            {
                return puppets[i];
            }
        }
        return NULL;
    }

    private function FindPuppetByNpc(npc : CNewNPC) : r_CoopPuppet
    {
        var i : int;

        for(i = 0; i < puppets.Size(); i += 1)
        {
            if(puppets[i].npc == npc)
            {
                return puppets[i];
            }
        }
        return NULL;
    }

    public function IsPuppet(npc : CNewNPC) : bool
    {
        if(FindPuppetByNpc(npc))
        {
            return true;
        }
        return false;
    }

    // damage the local player dealt to a puppet (after this game's stats, resistances and crits) goes to the
    // leader as a fraction of max health; the caller then zeroes it here
    public function OnPuppetDamaged(npc : CNewNPC, action : W3DamageAction)
    {
        var p : r_CoopPuppet;
        var hit : r_CoopHit;
        var dmg, maxHp : float;

        p = FindPuppetByNpc(npc);
        if(!p || !p.alive)
        {
            return;
        }
        OpenReactionWindow(p);
        if(action.attacker != thePlayer)
        {
            return;
        }
        // the base game plays its hit sound a moment later, off the hit animation; this is the mark to check
        p.hitSoundAt = WO_Now() + 0.05;
        p.hitSoundHeavy = action.GetHitReactionType() == EHRT_Heavy;

        if(npc.UsesVitality())
        {
            dmg = action.processedDmg.vitalityDamage;
        }
        else
        {
            dmg = action.processedDmg.essenceDamage;
        }
        maxHp = npc.GetMaxHealth();
        if(dmg <= 0 || maxHp <= 0)
        {
            return;
        }

        hit = NewHit(p);
        hit.frac = MinF(1, dmg / maxHp);
        hit.reaction = (int)action.GetHitReactionType();
        lastHitFrac = hit.frac;
        if(action.IsActionMelee())
        {
            meleeHitsSent += 1;
        }
        if(action.IsActionWitcherSign())
        {
            signHitsSent += 1;
        }
        if((W3Petard)action.causer)
        {
            bombHitsSent += 1;
        }
        else if((W3BoltProjectile)action.causer)
        {
            boltHitsSent += 1;
        }
        // its effects are added after the damage; OnAfterDamage puts them on this hit
        lastPuppetAction = action;
        lastPuppetHit = hit;

        p.hp = MaxF(0.001, p.hp - hit.frac);
        p.predictUntil = WO_Now() + 0.6;
    }

    // After this player's hit on a puppet was fully processed: the effects it applied (Igni's burning, Aard's
    // knockdown, ...) go to the leader with the hit, or alone if it did no damage. Damage over time stays here:
    // this world's effect ticks with this player's skills and its ticks are claimed, and the leader's copy of the
    // effect does no damage (a ghost's own damage is dropped there).
    public function OnAfterDamage(action : W3DamageAction)
    {
        var p : r_CoopPuppet;
        var hit : r_CoopHit;
        var effects : array<EEffectType>;
        var i : int;

        if(action.attacker != thePlayer || action.IsDoTDamage())
        {
            return;
        }
        p = FindPuppetByNpc((CNewNPC)action.victim);
        if(!p || !p.alive)
        {
            return;
        }
        action.GetEffectTypes(effects);
        if(effects.Size() == 0)
        {
            return;
        }
        if(action == lastPuppetAction && pendingHits.Contains(lastPuppetHit))
        {
            hit = lastPuppetHit;
        }
        else
        {
            hit = NewHit(p);
            if(action.IsActionWitcherSign())
            {
                signHitsSent += 1;
            }
        }
        for(i = 0; i < effects.Size(); i += 1)
        {
            hit.effects.PushBack((int)effects[i]);
        }
        hitEffectsSent += effects.Size();
    }

    // An effect this player put straight on a puppet, not through a hit (Axii's confusion and stagger, Yrden's
    // slowdown): sent alone with its length, as an effect-only hit, so the leader's monster gets it too (its
    // resistances decide). The same one on the same puppet at most every 0.5 s; one put on again and again in short
    // pieces (Yrden's 0.1 s slowdown while the monster stands in it) lasts until the next. Axii's puppet skill
    // (EET_AxiiGuardMe) stays here.
    public function OnOwnDirectEffect(victim : CActor, type : EEffectType, length : float, creator : CGameplayEntity)
    {
        var p : r_CoopPuppet;
        var hit : r_CoopHit;
        var key : string;
        var now : float;
        var i : int;

        if(wasHost || processingDamage > 0 || creator != thePlayer || type == EET_AxiiGuardMe)
        {
            return;
        }
        p = FindPuppetByNpc((CNewNPC)victim);
        if(!p || !p.alive)
        {
            return;
        }
        now = WO_Now();
        // (one entry per monster and kind: those older than the limit go, or a long session piles them up)
        if(ownEffectKeys.Size() > 64)
        {
            for(i = ownEffectKeys.Size() - 1; i >= 0; i -= 1)
            {
                if(now - ownEffectAts[i] >= 0.5)
                {
                    ownEffectKeys.Erase(i);
                    ownEffectAts.Erase(i);
                }
            }
        }
        key = p.netId + ":" + (int)type;
        i = ownEffectKeys.FindFirst(key);
        if(i >= 0)
        {
            if(now - ownEffectAts[i] < 0.5)
            {
                return;
            }
        }
        if(i < 0)
        {
            ownEffectKeys.PushBack(key);
            ownEffectAts.PushBack(now);
        }
        else
        {
            ownEffectAts[i] = now;
        }
        if(length > 0 && length < 0.6)
        {
            length = 0.6;
        }
        hit = NewHit(p);
        hit.effects.PushBack((int)type);
        hit.lengths.PushBack(length);
        ownEffectsSent += 1;
    }

    private function NewHit(p : r_CoopPuppet) : r_CoopHit
    {
        var hit : r_CoopHit;

        hit = new r_CoopHit in this;
        hit.seq = nextHitSeq;
        hit.netId = p.netId;
        p.myHits += 1;
        nextHitSeq += 1;
        pendingHits.PushBack(hit);
        if(pendingHits.Size() > 32)
        {
            pendingHits.Erase(0);
        }
        hitsSent += 1;
        nextHitSendAt = 0;
        return hit;
    }

    private function PruneHits(lastSeq : int)
    {
        var i : int;

        for(i = pendingHits.Size() - 1; i >= 0; i -= 1)
        {
            if(pendingHits[i].seq <= lastSeq)
            {
                pendingHits.Erase(i);
            }
        }
    }

    // resends every unacknowledged hit until the leader's snapshot acknowledges it
    private function SendHits(now : float)
    {
        var text : string;
        var i, j : int;

        if(pendingHits.Size() == 0 && lastHitSentCount == 0 && hurtAck == lastSentHurtAck && !leaderListsMyHurts)
        {
            return;
        }
        if(!DueNow(now, nextHitSendAt, sendInterval))
        {
            return;
        }

        text = "coop hit " + leaderName + " " + leaderEpoch + " " + session + " " + hurtAck + " " + pendingHits.Size();
        for(i = 0; i < pendingHits.Size(); i += 1)
        {
            text += " " + pendingHits[i].seq + " " + pendingHits[i].netId + " " + FloatToStringPrec(pendingHits[i].frac, 4);
            text += " " + (pendingHits[i].effects.Size() + 1) + " r:" + pendingHits[i].reaction;
            for(j = 0; j < pendingHits[i].effects.Size(); j += 1)
            {
                text += " " + pendingHits[i].effects[j];
                if(j < pendingHits[i].lengths.Size())
                {
                    if(pendingHits[i].lengths[j] != 0)
                    {
                        text += ":" + FloatToStringPrec(pendingHits[i].lengths[j], 1);
                    }
                }
            }
        }
        WO_Send(text);
        lastHitSentCount = pendingHits.Size();
        lastSentHurtAck = hurtAck;
    }

    // ---------------------------------------------------------------- journal (milestone 3)

    // Every game records its quest and objective updates (the HUD hears about all of them, also the quest
    // system's own); the leader sends them, and members apply the ones that move them forward.
    public function OnJournalChange(journalEntry : CJournalBase)
    {
        var tag : name;
        var status, i : int;

        if(!journalEntry || applyingJournal)
        {
            return;
        }
        tag = journalEntry.GetUniqueScriptTag();
        if(!IsNameValid(tag))
        {
            return;
        }
        status = (int)theGame.GetJournalManager().GetEntryStatus(journalEntry);

        i = journalTags.FindFirst(tag);
        if(i < 0)
        {
            journalTags.PushBack(tag);
            journalStatus.PushBack(status);
            if(journalTags.Size() > 48)
            {
                journalTags.Erase(0);
                journalStatus.Erase(0);
            }
        }
        else
        {
            journalStatus[i] = status;
        }
        lastJournalSend = -999;
    }

    // The list outlives a loaded save, so before it is sent every entry is put where the journal has it now, and one
    // this game has not reached (any more) goes.
    private function RecheckJournal()
    {
        var status, i : int;

        for(i = journalTags.Size() - 1; i >= 0; i -= 1)
        {
            status = JournalStatusOf(journalTags[i]);
            if(status > (int)JS_Inactive)
            {
                journalStatus[i] = status;
            }
            else
            {
                journalTags.Erase(i);
                journalStatus.Erase(i);
            }
        }
    }

    private function TrackingChanged() : bool
    {
        var manager : CWitcherJournalManager;
        var trackedTag, highlightedTag : name;

        manager = theGame.GetJournalManager();
        if(manager.GetTrackedQuest())
        {
            trackedTag = manager.GetTrackedQuest().GetUniqueScriptTag();
        }
        if(manager.GetHighlightedObjective())
        {
            highlightedTag = manager.GetHighlightedObjective().GetUniqueScriptTag();
        }
        if(trackedTag == sentTrackedQuest && highlightedTag == sentHighlighted)
        {
            return false;
        }
        sentTrackedQuest = trackedTag;
        sentHighlighted = highlightedTag;
        return true;
    }

    // "jr epoch tick trackedQuest highlightedObjective scene skipSeq skipValue count {tag status} rewardSeq
    // rewardCount {seq reward multiplier onItems}"; the tick changes every send so a member that joins later
    // still gets it (the client passes unchanged state once)
    private function SendJournal(now : float)
    {
        var text : string;
        var i : int;

        if(now - lastJournalSend < 1.0)
        {
            return;
        }
        RecheckJournal();
        journalTick += 1;
        text = "coop jr " + epoch + " " + journalTick + " " + CoopEncode(NameToString(sentTrackedQuest))
            + " " + CoopEncode(NameToString(sentHighlighted)) + " " + CoopEncode(currentScene) + " " + sceneSkipSeq
            + " " + sceneSkipValue + " " + journalTags.Size();
        for(i = 0; i < journalTags.Size(); i += 1)
        {
            // tags can contain spaces ("Win unique card from crossroads innkeeper A485F434-...")
            text += " " + CoopEncode(NameToString(journalTags[i])) + " " + journalStatus[i];
        }
        text += " " + rewardSeq + " " + rewardNames.Size();
        for(i = 0; i < rewardNames.Size(); i += 1)
        {
            text += " " + rewardSeqs[i] + " " + CoopEncode(NameToString(rewardNames[i]))
                + " " + FloatToStringPrec(rewardMults[i], 2) + " " + rewardItemMults[i];
        }
        WO_Send(text);
        lastJournalSend = now;
    }

    // "jn epoch tick page pages count {tag status}": one page of every quest this game knows and their
    // objectives, in turn. A cycle takes a minute or so on a late save; nothing here is urgent, the change
    // list carries what just happened.
    private function SendJournalSnapshot(now : float)
    {
        var text : string;
        var pages, first, last, i : int;

        if(now - snapAt < 1.5)
        {
            return;
        }
        // Nothing here is urgent - the change list carries what just happened - so it keeps out of the way of a
        // fight, where the line this would add is a page of journal against every monster's every move.
        if(thePlayer.IsInCombat() || SomethingHostileLives())
        {
            snapAt = now;
            return;
        }
        snapAt = now;
        if(snapPage == 0)
        {
            // Only what this game has reached: an entry that is still inactive here can advance nobody, and
            // most of a journal is inactive objectives of quests not come to yet. What is active goes in the
            // first pages, every cycle - that is the part a member needs to see the same world - and what is
            // already done or failed follows, which on a long save is most of the list.
            BuildJournalIndex();
            snapTags.Clear();
            for(i = 0; i < journalIndexTags.Size(); i += 1)
            {
                if(JournalStatusOf(journalIndexTags[i]) == (int)JS_Active)
                {
                    snapTags.PushBack(journalIndexTags[i]);
                }
            }
            snapActive = snapTags.Size();
            for(i = 0; i < journalIndexTags.Size(); i += 1)
            {
                if(JournalStatusOf(journalIndexTags[i]) > (int)JS_Active)
                {
                    snapTags.PushBack(journalIndexTags[i]);
                }
            }
        }
        if(snapTags.Size() == 0)
        {
            return;
        }
        first = snapPage * 32;
        if(first >= snapTags.Size())
        {
            snapPage = 0;
            return;   // the cycle starts again on the next send, with the journal walked afresh
        }
        last = Min(first + 32, snapTags.Size());
        pages = (snapTags.Size() + 31) / 32;
        snapTick += 1;
        text = "coop jn " + epoch + " " + snapTick + " " + snapPage + " " + pages + " " + (last - first);
        for(i = first; i < last; i += 1)
        {
            text += " " + CoopEncode(NameToString(snapTags[i])) + " " + JournalStatusOf(snapTags[i]);
        }
        snapPage += 1;
        WO_Send(text);
    }

    // Forward only, like the change list, and quiet: a snapshot says what the leader's journal holds, which on
    // a save that is further along than the leader's would otherwise report every old quest as "behind".
    private function OnJournalSnapshot(sender : string, count : int)
    {
        var manager : CWitcherJournalManager;
        var journalEntry : CJournalBase;
        var tag : name;
        var status, current, n, i, idx : int;

        if(GetRole() != 2 || sender != leaderName || leaderEpoch == 0 || count < 6
            || StringToInt(WO_Str(1), 0) != leaderEpoch)
        {
            return;
        }
        manager = theGame.GetJournalManager();
        snapPages += 1;
        n = StringToInt(WO_Str(5), 0);
        idx = 6;
        for(i = 0; i < n && idx + 1 < count; i += 1)
        {
            tag = WO_NameAt(idx);
            status = StringToInt(WO_Str(idx + 1), 0);
            idx += 2;
            if(journalMirrorOff)
            {
                HearJournal(tag, status);
                continue;
            }

            journalEntry = FindJournalEntry(tag);
            if(!journalEntry)
            {
                journalMissing += 1;
            }
            else
            {
                current = (int)manager.GetEntryStatus(journalEntry);
                if(JournalAdvances(current, status))
                {
                    applyingJournal = true;
                    manager.ActivateEntry(journalEntry, (EJournalStatus)status, true, true);
                    applyingJournal = false;
                    snapsApplied += 1;
                    lastSnapApplied = tag;
                    lastSnapStatus = status;
                }
            }
        }
    }

    // quest_graph: with the mirror off a member takes nothing from the leader's journal but keeps what it heard, so
    // whatever moves its journal is its own quest graph, and that can be held against the leader's
    public function SetJournalMirrorForTest(on : bool)
    {
        journalMirrorOff = !on;
        heardTags.Clear();
        heardStatus.Clear();
    }

    private function HearJournal(tag : name, status : int)
    {
        var at : int;

        at = heardTags.FindFirst(tag);
        if(at < 0)
        {
            heardTags.PushBack(tag);
            heardStatus.PushBack(status);
        }
        else
        {
            heardStatus[at] = status;
        }
    }

    public function HeardCount() : int
    {
        return heardTags.Size();
    }

    public function HeardTagAt(i : int) : name
    {
        return heardTags[i];
    }

    public function HeardStatusAt(i : int) : int
    {
        return heardStatus[i];
    }

    // the bots have no second save to join with: this drops the change list, leaving the snapshot as the only
    // way the leader's progress can reach a member
    public function ClearJournalChangesForTest()
    {
        journalTags.Clear();
        journalStatus.Clear();
    }

    private function OnJournal(sender : string, count : int)
    {
        var manager : CWitcherJournalManager;
        var journalEntry : CJournalBase;
        var tag, trackedTag, highlightedTag : name;
        var status, current, n, i, idx : int;

        if(GetRole() != 2 || sender != leaderName || leaderEpoch == 0 || count < 9 || StringToInt(WO_Str(1), 0) != leaderEpoch)
        {
            return;
        }

        manager = theGame.GetJournalManager();
        journalMessages += 1;
        if(WO_Str(3) != "-")
        {
            trackedTag = WO_NameAt(3);
        }
        if(WO_Str(4) != "-")
        {
            highlightedTag = WO_NameAt(4);
        }
        ApplyLeaderSkip(CoopDecode(WO_Str(5)), StringToInt(WO_Str(6), 0), StringToInt(WO_Str(7), 0));

        n = StringToInt(WO_Str(8), 0);
        idx = 9;
        for(i = 0; i < n && idx + 1 < count; i += 1)
        {
            // the client restores the spaces of encoded fields, so this is the exact tag
            tag = WO_NameAt(idx);
            status = StringToInt(WO_Str(idx + 1), 0);
            idx += 2;

            lastJournalSeen = NameToString(tag) + "=" + status;
            if(journalMirrorOff)
            {
                HearJournal(tag, status);
                continue;
            }
            journalEntry = FindJournalEntry(tag);
            if(!journalEntry)
            {
                journalMissing += 1;
                continue;
            }
            current = (int)manager.GetEntryStatus(journalEntry);
            if(JournalAdvances(current, status))
            {
                applyingJournal = true;
                manager.ActivateEntry(journalEntry, (EJournalStatus)status, true, true);
                applyingJournal = false;
                journalApplied += 1;
                lastJournalApplied = tag;
                lastJournalAppliedStatus = status;
            }
            else if(current != status)
            {
                TellQuestIsBehind(tag, current, status);
            }
        }

        ApplyLeaderRewards(idx, count);

        // after the statuses: a quest the leader just activated can be tracked here too
        ApplyLeaderTracking(trackedTag, highlightedTag);
    }

    // The leader's tracked quest and highlighted objective, applied when the leader changes them (so a member
    // can still track something else in between) and only for quests that are active here.
    private function ApplyLeaderTracking(trackedTag : name, highlightedTag : name)
    {
        var manager : CWitcherJournalManager;
        var journalQuest : CJournalQuest;
        var journalObjective : CJournalQuestObjective;

        manager = theGame.GetJournalManager();
        if(trackedTag != leaderTrackedQuest)
        {
            journalQuest = (CJournalQuest)FindJournalEntry(trackedTag);
            if(!IsNameValid(trackedTag) || (journalQuest && manager.GetEntryStatus(journalQuest) == JS_Active))
            {
                leaderTrackedQuest = trackedTag;
            }
            if(journalQuest && manager.GetEntryStatus(journalQuest) == JS_Active && manager.GetTrackedQuest() != journalQuest)
            {
                manager.SetTrackedQuest(journalQuest);
                trackedApplied += 1;
                lastTrackedApplied = trackedTag;
            }
        }
        if(highlightedTag != leaderHighlighted)
        {
            journalObjective = (CJournalQuestObjective)FindJournalEntry(highlightedTag);
            if(!IsNameValid(highlightedTag) || (journalObjective && manager.GetEntryStatus(journalObjective) == JS_Active))
            {
                leaderHighlighted = highlightedTag;
            }
            if(journalObjective && manager.GetEntryStatus(journalObjective) == JS_Active)
            {
                manager.SetHighlightedObjective(journalObjective);
            }
        }
    }

    // ---------------------------------------------------------------- quest rewards

    // Every reward the game hands this player passes through CR4Game.OnGiveReward, whichever quest, scene or
    // place pays it, so that is where they are all caught.
    public function OnRewardGiven(target : CEntity, rewardName : name)
    {
        var mult : SRewardMultiplier;
        var onItems : int;

        if(target != thePlayer || !IsNameValid(rewardName))
        {
            return;   // a reward put into a chest belongs to that chest, which each world has its own of
        }
        SettleRewards();
        rewardMark += 1;
        FactsSet("wo_reward_run", epoch);
        FactsSet("wo_reward_mark", rewardMark);
        RememberOwnReward(rewardName);
        if(applyingReward)
        {
            return;   // one of the leader's, being given here: it does not go back out
        }
        // read before the game's own handler, which takes the multiplier off again once it has paid
        mult = thePlayer.GetRewardMultiplierData(rewardName);
        if(mult.isItemMultiplier)
        {
            onItems = 1;
        }
        rewardSeq += 1;
        rewardNames.PushBack(rewardName);
        rewardSeqs.PushBack(rewardSeq);
        rewardMults.PushBack(mult.rewardMultiplier);
        rewardItemMults.PushBack(onItems);
        if(rewardNames.Size() > 8)
        {
            rewardNames.Erase(0);
            rewardSeqs.Erase(0);
            rewardMults.Erase(0);
            rewardItemMults.Erase(0);
        }
        rewardsShared += 1;
        lastJournalSend = -999;   // with the next journal list, now rather than in a second
    }

    // After a load: what was paid past the save's mark is gone from this game. It no longer counts as had, and the
    // leader's rewards among it are owed again - the leader paid them once and will not send them as new.
    private function SettleRewards()
    {
        var savedMark, i : int;

        if(!rewardsUnsettled)
        {
            return;
        }
        rewardsUnsettled = false;
        if(FactsQuerySum("wo_reward_run") == epoch)
        {
            savedMark = FactsQuerySum("wo_reward_mark");
        }
        for(i = gotRewards.Size() - 1; i >= 0; i -= 1)
        {
            if(gotRewardMarks[i] > savedMark)
            {
                gotRewards.Erase(i);
                gotRewardAt.Erase(i);
                gotRewardMarks.Erase(i);
            }
        }
        for(i = leaderGave.Size() - 1; i >= 0; i -= 1)
        {
            if(leaderGaveMarks[i] > savedMark)
            {
                leaderGave.Erase(i);
                leaderGaveAt.Erase(i);
                leaderGaveMarks.Erase(i);
            }
        }
        i = 0;
        while(i < leaderPaid.Size())
        {
            if(leaderPaid[i].mark > savedMark)
            {
                leaderOwed.PushBack(leaderPaid[i]);
                leaderPaid.Erase(i);
            }
            else
            {
                i += 1;
            }
        }
    }

    // The leader's quest rewards, paid here too: the leader sends the reward's name and this game works out
    // what it is worth, so a member of another level gets the experience its own level earns. Only rewards
    // from after this member joined - replaying an hour of someone else's quests would pay it for a journey it
    // was never on - and never one this game has just paid itself, which is what two players finishing the
    // same quest would otherwise come to.
    private function ApplyLeaderRewards(idx : int, count : int)
    {
        var paid : r_CoopReward;
        var leaderSeq, n, i : int;

        if(idx + 1 >= count)
        {
            return;   // a leader from before this change says nothing about rewards
        }
        leaderSeq = StringToInt(WO_Str(idx), 0);
        n = StringToInt(WO_Str(idx + 1), 0);
        idx += 2;
        if(rewardBaseEpoch != leaderEpoch)
        {
            // just joined, or the leader restarted: what it paid before that is not this member's to earn
            rewardBaseEpoch = leaderEpoch;
            leaderRewardSeen = leaderSeq;
            leaderPaid.Clear();
            leaderOwed.Clear();
            return;
        }
        SettleRewards();
        while(leaderOwed.Size() > 0)
        {
            paid = leaderOwed[0];
            leaderOwed.Erase(0);
            rewardsRepaid += 1;
            PayLeaderReward(paid);
        }
        for(i = 0; i < n && idx + 3 < count; i += 1)
        {
            paid = new r_CoopReward in this;
            paid.seq = StringToInt(WO_Str(idx), 0);
            paid.rewardName = WO_NameAt(idx + 1);
            paid.mult = StringToFloat(WO_Str(idx + 2), 1.0);
            paid.onItems = StringToInt(WO_Str(idx + 3), 0) == 1;
            idx += 4;
            if(paid.seq <= leaderRewardSeen || !IsNameValid(paid.rewardName))
            {
                continue;   // heard already; the list is sent again against a lost packet
            }
            leaderRewardSeen = paid.seq;
            PayLeaderReward(paid);
        }
    }

    private function PayLeaderReward(paid : r_CoopReward)
    {
        leaderPaid.PushBack(paid);
        if(leaderPaid.Size() > 64)
        {
            leaderPaid.Erase(0);
        }
        if(GaveRewardItself(paid.rewardName))
        {
            paid.mark = gotRewardMarks[gotRewards.FindFirst(paid.rewardName)];
            rewardsOwn += 1;
            return;
        }
        // What the leader haggled the reward up (or down) to: its dialogue was not this player's, so
        // without this a member is paid the plain sum for a quest its friend talked the price up on. The
        // game's own handler takes the multiplier off again once it has paid.
        if(paid.mult != 1.0)
        {
            thePlayer.SetRewardMultiplier(paid.rewardName, paid.mult, paid.onItems);
            rewardsHaggled += 1;
        }
        applyingReward = true;
        theGame.GiveReward(paid.rewardName, thePlayer);
        applyingReward = false;
        if(paid.mult != 1.0)
        {
            // the game's handler only clears it when the reward paid crowns, and this one is ours to clear
            thePlayer.RemoveRewardMultiplier(paid.rewardName);
        }
        paid.mark = rewardMark;
        RememberLeaderReward(paid.rewardName);
        rewardsApplied += 1;
        lastRewardApplied = paid.rewardName;
    }

    private function RememberLeaderReward(rewardName : name)
    {
        var now : float;
        var i : int;

        now = WO_Now();
        i = leaderGave.FindFirst(rewardName);
        if(i >= 0)
        {
            leaderGaveAt[i] = now;
            leaderGaveMarks[i] = rewardMark;
            return;
        }
        leaderGave.PushBack(rewardName);
        leaderGaveAt.PushBack(now);
        leaderGaveMarks.PushBack(rewardMark);
        if(leaderGave.Size() > 32)
        {
            leaderGave.Erase(0);
            leaderGaveAt.Erase(0);
            leaderGaveMarks.Erase(0);
        }
    }

    // This game's own quest paying a reward its leader has already paid it for. `GaveRewardItself` catches the
    // other order - this game got there first, so the leader's copy is dropped - but not this one, and gold and
    // items cannot be taken back once they are in the pack, so it has to be refused rather than undone. The
    // member usually trails its leader through a quest by minutes, not seconds, which is why this reaches as
    // far back as the other direction does and not merely far enough for the cutscene case that found it.
    public function SkipOwnReward(target : CEntity, rewardName : name) : bool
    {
        var i : int;

        if(applyingReward || GetRole() != 2 || target != thePlayer || !IsNameValid(rewardName))
        {
            return false;
        }
        SettleRewards();
        i = leaderGave.FindFirst(rewardName);
        if(i < 0 || WO_Now() - leaderGaveAt[i] >= SameStepWindow())
        {
            return false;
        }
        // the game's own handler would have taken this off once it had paid, and it is not going to run
        thePlayer.RemoveRewardMultiplier(rewardName);
        rewardsRefused += 1;
        lastRewardApplied = rewardName;
        return true;
    }

    private function RememberOwnReward(rewardName : name)
    {
        var now : float;
        var i : int;

        now = WO_Now();
        i = gotRewards.FindFirst(rewardName);
        if(i >= 0)
        {
            gotRewardAt[i] = now;
            gotRewardMarks[i] = rewardMark;
            return;
        }
        gotRewards.PushBack(rewardName);
        gotRewardAt.PushBack(now);
        gotRewardMarks.PushBack(rewardMark);
        if(gotRewards.Size() > 32)
        {
            gotRewards.Erase(0);
            gotRewardAt.Erase(0);
            gotRewardMarks.Erase(0);
        }
    }

    // How long two games are taken to be on the same quest step. Ten minutes: long enough that two players
    // working through one quest at their own pace are not paid twice for it, short enough that a reward which
    // can honestly be earned again - a horse race - still pays. Both directions use it, because they are the
    // same question asked from either side, and a different answer each way would make the outcome depend on
    // nothing but which game happened to get there first.
    private function SameStepWindow() : float
    {
        return 600.0;
    }

    private function GaveRewardItself(rewardName : name) : bool
    {
        var i : int;

        i = gotRewards.FindFirst(rewardName);
        return i >= 0 && WO_Now() - gotRewardAt[i] < SameStepWindow();
    }

    public function SetFactCorrectForTest(on : bool)
    {
        factCorrectOff = !on;
    }

    // the bots have no quest to finish: they name a reward
    public function GiveRewardForTest(rewardName : name)
    {
        theGame.GiveReward(rewardName, thePlayer);
    }

    // ---------------------------------------------------------------- quest facts

    // A save was loaded (or a region entered): fact changes count from here, and the rewards this game remembers are
    // held against what the save has before they are used again.
    public function OnSessionStart()
    {
        EnsureIds();
        theGame.r_getMultiplayerClient().resumeTrades();
        rewardsUnsettled = true;
        factsReady = WO_FactsBaseline();
        nextFactsTry = WO_Now() + 2;
    }

    // the facts DB may not be readable yet when the player spawns
    private function RetryFactsBaseline(now : float)
    {
        if(!factsReady && now >= nextFactsTry)
        {
            factsReady = WO_FactsBaseline();
            nextFactsTry = now + 2;
        }
    }

    public function FactsReady() : bool
    {
        return factsReady;
    }

    // How much of a fact's sum here was mirrored from the leader rather than earned in this game. Kept for the last
    // 500 facts: one that is forgotten counts as this game's own, so it stays even when the leader's goes.
    private function LeaderFactShare(id : string) : int
    {
        var i : int;

        i = factShareIds.FindFirst(id);
        if(i < 0)
        {
            return 0;
        }
        return factShareVals[i];
    }

    private function SetLeaderFactShare(id : string, value : int)
    {
        var i : int;

        i = factShareIds.FindFirst(id);
        if(i >= 0 && value == 0)
        {
            factShareIds.Erase(i);
            factShareVals.Erase(i);
            return;
        }
        if(i >= 0)
        {
            factShareVals[i] = value;
            return;
        }
        if(value == 0)
        {
            return;
        }
        factShareIds.PushBack(id);
        factShareVals.PushBack(value);
        if(factShareIds.Size() > 500)
        {
            factShareIds.Erase(0);
            factShareVals.Erase(0);
        }
    }

    // "fx epoch tick page pages count {id sum}": one page of the facts this session changed, in turn
    private function SendFacts(now : float)
    {
        var page : string;

        if(!factsReady || now - lastFactsSend < 0.5)
        {
            return;
        }
        lastFactsSend = now;
        page = WO_FactsPage(40);
        if(page != "")
        {
            factsTick += 1;
            WO_Send("coop fx " + epoch + " " + factsTick + " " + page);
        }
    }

    // A fact goes up to the leader's sum, and comes down again only as far as this game's own play put it (a member
    // that is further along keeps its own value). What this game's own play put into a fact is counted apart from what
    // was mirrored here, because the two add up: both players reaching the same quest step raised the same
    // fact, and a sum holding two games' worth is not what either game has done.
    private function OnFacts(sender : string, count : int)
    {
        var id : string;
        var sum, current, share, mine, want, n, i, idx : int;

        if(GetRole() != 2 || sender != leaderName || leaderEpoch == 0 || count < 6 || StringToInt(WO_Str(1), 0) != leaderEpoch)
        {
            return;
        }

        n = StringToInt(WO_Str(5), 0);
        idx = 6;
        for(i = 0; i < n && idx + 1 < count; i += 1)
        {
            id = WO_Str(idx);
            sum = StringToInt(WO_Str(idx + 1), 0);
            idx += 2;

            current = FactsQuerySum(id);
            share = LeaderFactShare(id);
            if(share > current)
            {
                share = current;   // the fact was cleared under us, or the share is from before a reload
            }
            mine = current - share;
            want = sum;
            if(mine > want)
            {
                want = mine;   // further along than the leader: that progress is this game's own
            }
            if(want > current)
            {
                FactsAdd(id, want - current);
                SetLeaderFactShare(id, share + want - current);
                factsApplied += 1;
                lastFactApplied = id;
            }
            else if(want < current)
            {
                // Both games did the same thing and the sum holds both, or the leader's fact went down again (many
                // only hold for a moment of a quest): put it back to one game's worth, or to none.
                // FactsSet is a remove and an add, so the fact's separate entries and their times go with it,
                // which is why this is only reached when the sum is actually wrong.
                if(!factCorrectOff)
                {
                    if(want == 0)
                    {
                        FactsRemove(id);
                    }
                    else
                    {
                        FactsSet(id, want);
                    }
                    SetLeaderFactShare(id, want - mine);
                    factsCorrected += 1;
                    lastFactApplied = id;
                }
            }
        }
    }

    // ---------------------------------------------------------------- scenes

    public function OnSceneStarted(scene : CStoryScene)
    {
        cinematic = false;
        if(scene)
        {
            currentScene = scene.GetPath();
        }
        sceneIsTest = false;
        sceneIdleSince = 0;
        sceneSeq += 1;
        SendSceneNow();
        SendSceneLine();
    }

    public function OnSceneEnded()
    {
        currentScene = "";
        cinematic = false;
        sceneIsTest = false;
        sceneIdleSince = 0;
        SendSceneNow();
        SendSceneLine();
    }

    // "sc epoch seq path kind": the scene this game just entered or left, sent from the scene hook itself so a
    // member hears it at once (the leader's own tick keeps running during a scene, but a second of waiting is a
    // second of the cutscene). Only a leader sends it: a member follows its leader, not the other way about.
    private function SendSceneLine()
    {
        var kind : int;

        if(GetRole() != 1)
        {
            return;
        }
        if(currentScene != "")
        {
            kind = 1;
            if(theGame.IsCurrentlyPlayingNonGameplayScene() || thePlayer.IsInNonGameplayCutscene())
            {
                kind = 2;
            }
        }
        sceneLineAt = WO_Now();
        sceneTick += 1;
        WO_Send("coop sc " + epoch + " " + sceneTick + " " + sceneSeq + " " + CoopEncode(currentScene)
            + " " + kind);
    }

    private function OnScenePlay(sender : string, count : int)
    {
        var path : string;
        var seq : int;

        sceneLines += 1;
        if(GetRole() != 2 || sender != leaderName || leaderEpoch == 0 || count < 6
            || StringToInt(WO_Str(1), 0) != leaderEpoch)
        {
            return;
        }
        if(followEpoch != leaderEpoch)
        {
            // another leader, or its game was started again: it counts its scenes from 1
            followEpoch = leaderEpoch;
            followSeq = 0;
            followDone = 0;
        }
        seq = StringToInt(WO_Str(3), 0);
        path = CoopDecode(WO_Str(4));
        if(path == "")
        {
            // the leader's scene is over: a scene this game followed should end with it
            if(followEndedAt == 0 && currentScene != "" && followedScene != ""
                && StrLower(currentScene) == StrLower(followedScene))
            {
                followEndedAt = WO_Now();
            }
            followPath = "";
            followInputs.Clear();
            return;
        }
        if(seq == followDone || seq == followSeq)
        {
            return;
        }
        followSeq = seq;
        followPath = path;
        followKind = StringToInt(WO_Str(5), 0);
        followTry = 0;
        followEndedAt = 0;
        followSkips = 0;
        followInputs.Clear();
        followSince = WO_Now();
        followNextAt = followSince + 0.3;
    }

    // Whether the leader says it is in a cutscene rather than a scene with gameplay. The kind that rides with
    // the path is what the engine knew the instant the scene began, which can still be "gameplay"; the
    // presence flag in the leader's own snapshot is read while the scene plays, so it settles the matter.
    private function LeaderInCutscene() : bool
    {
        var p : r_RemotePlayer;

        if(followKind == 2)
        {
            return true;
        }
        p = mpghosts_getPlayer(leaderName);
        return p && p.inCutscene;
    }

    public function FollowCutscenesOn() : bool
    {
        if(followForced)
        {
            return true;
        }
        return theGame.GetInGameConfigWrapper().GetVarValue('MPGhosts_Main', 'MPGhosts_FollowCutscenes');
    }

    // the bots have no options menu: a changed option does not survive the config being applied again
    public function SetFollowForTest(on : bool)
    {
        followForced = on;
    }

    // The scene's inputs, the likeliest first: the editor's default name, then the ones that lead straight
    // into a cinematic section (the table marks those with a '*'), then the rest in the order the scene lists
    // them. A scene with one input is the common case; the tries stop well before a dialogue hub's dozens.
    private function FollowInputsFor(path : string) : array<string>
    {
        var named, cinematic, rest, ordered : array<string>;
        var pieces : array<string>;
        var piece : string;
        var i : int;

        pieces = StrSplit(WO_SceneInputs(path), "|");
        for(i = 0; i < pieces.Size(); i += 1)
        {
            piece = pieces[i];
            if(StrEndsWith(piece, "*"))
            {
                cinematic.PushBack(StrLeft(piece, StrLen(piece) - 1));
            }
            else if(piece == "Input")
            {
                named.PushBack(piece);
            }
            else if(piece != "")
            {
                rest.PushBack(piece);
            }
        }
        for(i = 0; i < named.Size(); i += 1)
        {
            ordered.PushBack(named[i]);
        }
        for(i = 0; i < cinematic.Size(); i += 1)
        {
            ordered.PushBack(cinematic[i]);
        }
        for(i = 0; i < rest.Size(); i += 1)
        {
            ordered.PushBack(rest[i]);
        }
        return ordered;
    }

    // One try every 1.5 s while the leader is in the scene, at most four: PlayScene is silent when the input
    // is not the leader's or when the scene's people are missing here, so there is nothing to undo.
    private function FollowLeaderScene(now : float)
    {
        var scene : CStoryScene;
        var input : string;

        if(followEndedAt > 0)
        {
            LetFollowedSceneGo(now);
        }
        if(followPath == "")
        {
            return;
        }
        if(StrLower(currentScene) == StrLower(followPath))
        {
            sceneFollows += 1;
            lastFollowFault = "";
            followedScene = currentScene;
            LogSync("CF", followTry, 0, lastFollowInput);
            followDone = followSeq;
            followPath = "";
            followInputs.Clear();
            return;
        }
        if(now - followSince > 30.0)
        {
            lastFollowFault = "gave up waiting";
            followDone = followSeq;
            followPath = "";
            followInputs.Clear();
            return;
        }

        // reasons that can pass while this cutscene still runs: hold the scene and try again later
        lastFollowFault = "";
        if(!FollowCutscenesOn())
        {
            lastFollowFault = "switched off";
        }
        else if(currentScene != "")
        {
            lastFollowFault = "in a scene already";
        }
        else if(!thePlayer.IsAlive())
        {
            lastFollowFault = "dead";
        }
        else if(thePlayer.IsInCombat())
        {
            lastFollowFault = "in combat";
        }
        else if(!LeaderNear())
        {
            lastFollowFault = "the leader is not near";
        }
        if(lastFollowFault != "")
        {
            return;
        }
        if(!LeaderInCutscene())
        {
            // a scene with gameplay, or the kind not settled yet: dialogues are each player's own, and their
            // choices already follow the leader's
            if(now - followSince > 2.5)
            {
                lastFollowFault = "not a cutscene";
                followDone = followSeq;
                followPath = "";
            }
            return;
        }
        if(now < followNextAt)
        {
            return;
        }
        if(followTry == 0)
        {
            followInputs = FollowInputsFor(followPath);
            if(followInputs.Size() == 0)
            {
                lastFollowFault = "no inputs in the table";
                followDone = followSeq;
                followPath = "";
                return;
            }
        }
        if(followTry >= followInputs.Size() || followTry >= 4)
        {
            lastFollowFault = "tried " + followTry + " inputs, none played";
            followDone = followSeq;
            followPath = "";
            followInputs.Clear();
            return;
        }
        scene = (CStoryScene)LoadResource(followPath, true);
        if(!scene)
        {
            lastFollowFault = "the scene did not load";
            followDone = followSeq;
            followPath = "";
            return;
        }
        input = followInputs[followTry];
        lastFollowInput = input;
        followTry += 1;
        sceneFollowTries += 1;
        followNextAt = now + 1.5;
        theGame.GetStorySceneSystem().PlayScene(scene, input);
    }

    // The leader's scene ended while this game was still in the one it followed: give it a few seconds of its
    // own (the two scenes rarely run exactly together), then skip out, as a player would.
    private function LetFollowedSceneGo(now : float)
    {
        if(currentScene == "" || now - followEndedAt < 6.0)
        {
            if(currentScene == "")
            {
                followEndedAt = 0;
                followedScene = "";
            }
            return;
        }
        if(followSkips >= 3 || now < followNextAt)
        {
            return;
        }
        followSkips += 1;
        followNextAt = now + 1.0;   // a second apart, as a player pressing skip would be
        theGame.GetStorySceneSystem().SendSignal(SSST_Skip, 1);
    }

    // A scene whose end hook never came (one interrupted, or a kind CStoryScenePlayer does not report) would leave
    // this game saying it is in a scene for good: the others would hold copies of monsters that died here and keep
    // being offered the chance to wait for it. The flag standing while the engine says nothing is playing means it
    // is over - after a second of agreement, in case a scene starts between two ticks. (This loop does keep running
    // during a scene, measured at its usual 30 a second, which is what lets a member follow and skip along.)
    private function HealSceneFlag(now : float)
    {
        if(currentScene == "" || sceneIsTest)
        {
            sceneIdleSince = 0;
            return;
        }
        if(theGame.IsDialogOrCutscenePlaying() || thePlayer.IsInNonGameplayCutscene()
            || theGame.IsCurrentlyPlayingNonGameplayScene())
        {
            sceneIdleSince = 0;
            return;
        }
        if(sceneIdleSince == 0)
        {
            sceneIdleSince = now;
            return;
        }
        if(now - sceneIdleSince > 1.0)
        {
            LogSync("SH", 0, 0, currentScene);
            currentScene = "";
            cinematic = false;
            sceneIdleSince = 0;
            SendSceneNow();
            SendSceneLine();
        }
    }

    // the bots have no quest scene to share; they name one: a cutscene, or a conversation
    public function SetSceneForTest(path : string, optional talk : bool)
    {
        currentScene = path;
        sceneIsTest = path != "";
        cinematic = path != "" && !talk;
        sceneIdleSince = 0;
        if(path != "")
        {
            sceneSeq += 1;
        }
        SendSceneNow();
        SendSceneLine();
    }

    // what a leader who closed the game and started it again looks like to a member: another run, scenes from 1
    public function NewRunForTest()
    {
        epoch = RandRange(1000000000, 1);
        sceneSeq = 0;
    }

    // The leader skipped a line or cutscene: members in the same scene skip with it.
    public function OnLocalSkip(value : int)
    {
        if(!wasHost || applyingSkip)
        {
            return;
        }
        sceneSkipSeq += 1;
        sceneSkipValue = value;
        lastJournalSend = -999;
    }

    private function ApplyLeaderSkip(scene : string, skipSeq : int, skipValue : int)
    {
        var count, i : int;

        // a new scene of the leader's: its earlier skips belong to another scene
        if(scene != leaderSceneSeen)
        {
            leaderSceneSeen = scene;
            leaderSkipSeen = skipSeq;
            return;
        }
        if(skipSeq <= leaderSkipSeen)
        {
            return;
        }
        count = Min(skipSeq - leaderSkipSeen, 3);
        leaderSkipSeen = skipSeq;
        if(scene == "" || scene != currentScene)
        {
            return;
        }

        applyingSkip = true;
        for(i = 0; i < count; i += 1)
        {
            theGame.GetStorySceneSystem().SendSignal(SSST_Skip, skipValue);
        }
        applyingSkip = false;
        skipsApplied += count;
    }

    private function FindJournalEntry(tag : name) : CJournalBase
    {
        var journalEntry : CJournalBase;
        var i : int;

        journalEntry = theGame.GetJournalManager().GetEntryByTag(tag);
        if(journalEntry)
        {
            return journalEntry;
        }

        i = journalIndexTags.FindFirst(tag);
        if(i < 0 && WO_Now() - journalIndexBuiltAt > 5.0)
        {
            BuildJournalIndex();
            i = journalIndexTags.FindFirst(tag);
        }
        if(i >= 0)
        {
            return journalIndexEntries[i];
        }
        if(journalWireBuiltAt != journalIndexBuiltAt)
        {
            BuildJournalWireIndex();
        }
        i = journalWireTags.FindFirst(tag);
        if(i >= 0)
        {
            journalWireFound += 1;
            return journalWireEntries[i];
        }
        return NULL;
    }

    private function BuildJournalWireIndex()
    {
        var wire : name;
        var i : int;

        journalWireTags.Clear();
        journalWireEntries.Clear();
        for(i = 0; i < journalIndexTags.Size(); i += 1)
        {
            wire = WO_ToName(NameToString(journalIndexTags[i]));
            if(wire != journalIndexTags[i])
            {
                journalWireTags.PushBack(wire);
                journalWireEntries.PushBack(journalIndexEntries[i]);
            }
        }
        journalWireBuiltAt = journalIndexBuiltAt;
    }

    // Quests this game knows and their objectives, by unique tag: GetEntryByTag doesn't find objectives that
    // are still inactive here (the map menu walks the same hierarchy).
    private function BuildJournalIndex()
    {
        var quests : array<CJournalBase>;
        var journalQuest : CJournalQuest;
        var phase : CJournalQuestPhase;
        var child : CJournalBase;
        var i, j, k : int;

        journalIndexTags.Clear();
        journalIndexEntries.Clear();
        theGame.GetJournalManager().GetActivatedOfType('CJournalQuest', quests);
        for(i = 0; i < quests.Size(); i += 1)
        {
            journalQuest = (CJournalQuest)quests[i];
            if(!journalQuest)
            {
                continue;
            }
            journalIndexTags.PushBack(journalQuest.GetUniqueScriptTag());
            journalIndexEntries.PushBack(journalQuest);
            for(j = 0; j < journalQuest.GetNumChildren(); j += 1)
            {
                phase = (CJournalQuestPhase)journalQuest.GetChild(j);
                if(!phase)
                {
                    continue;
                }
                for(k = 0; k < phase.GetNumChildren(); k += 1)
                {
                    child = phase.GetChild(k);
                    if((CJournalQuestObjective)child)
                    {
                        journalIndexTags.PushBack(child.GetUniqueScriptTag());
                        journalIndexEntries.PushBack(child);
                    }
                }
            }
        }
        journalIndexBuiltAt = WO_Now();
    }

    // inactive -> active -> succeeded/failed; never back, never from one outcome to the other
    // The leader is further back on a quest than this game is. Their world is the one being played, so what this
    // player already finished may stand unfinished around them; said once per quest.
    private function TellQuestIsBehind(tag : name, mine : int, theirs : int)
    {
        if(!JournalAdvances(theirs, mine))
        {
            return;   // not behind, just different (failed where this one succeeded, say)
        }
        if(behindTold.Contains(tag))
        {
            return;
        }
        behindTold.PushBack(tag);
        questsBehind += 1;
        lastQuestBehind = NameToString(tag);
        LogSync("QB", mine, theirs, lastQuestBehind);
        theGame.GetGuiManager().ShowNotification(leaderName + " has not got as far as you in " + QuestLabel(tag)
            + ", and their world is the one you are both in");
    }

    // "q104_hunting_a_witch" reads better than nothing, and the journal's own title if it has one
    private function QuestLabel(tag : name) : string
    {
        var found : CJournalBase;
        var questFound : CJournalQuest;
        var title : string;

        found = FindJournalEntry(tag);
        questFound = (CJournalQuest)found;
        if(questFound)
        {
            title = GetLocStringById(questFound.GetTitleStringId());
            if(title != "")
            {
                return title;
            }
        }
        return NameToString(tag);
    }

    private function JournalAdvances(current : int, wanted : int) : bool
    {
        if(current == (int)JS_Inactive)
        {
            return wanted != (int)JS_Inactive;
        }
        if(current == (int)JS_Active)
        {
            return wanted == (int)JS_Success || wanted == (int)JS_Failed;
        }
        return false;
    }

    public function JournalStatusOf(tag : name) : int
    {
        var journalEntry : CJournalBase;

        journalEntry = FindJournalEntry(tag);
        if(!journalEntry)
        {
            return -1;
        }
        return (int)theGame.GetJournalManager().GetEntryStatus(journalEntry);
    }

    public function JournalRecorded(tag : name) : bool
    {
        return journalTags.Contains(tag);
    }

    // ---------------------------------------------------------------- diagnostics

    public function HostEnemyCount() : int
    {
        return hostEnemies.Size();
    }

    public function HostEnemyAt(i : int) : CNewNPC
    {
        return hostEnemies[i].npc;
    }

    public function HostNetIdOf(npc : CNewNPC) : int
    {
        var e : r_CoopHostEnemy;

        e = FindHostEnemyByNpc(npc);
        if(e)
        {
            return e.netId;
        }
        return 0;
    }

    public function PuppetCount() : int
    {
        return puppets.Size();
    }

    public function PuppetAt(i : int) : CNewNPC
    {
        return puppets[i].npc;
    }

    public function PuppetHostHp(i : int) : float
    {
        return puppets[i].hp;
    }

    public function PuppetAlive(i : int) : bool
    {
        return puppets[i].alive;
    }

    public function PuppetSpawned(i : int) : bool
    {
        return puppets[i].spawned;
    }

    // what this world makes of any body, for the tests (the same reading the body watch logs)
    public function BodyStateOf(npc : CNewNPC) : string
    {
        return BodyState(npc);
    }

    public function PuppetTarget(i : int) : Vector
    {
        return puppets[i].target;
    }

    public function PuppetInHitAnim(i : int) : bool
    {
        return puppets[i].npc.IsInHitAnim();
    }

    public function SuppressedCount() : int
    {
        return suppressed.Size();
    }

    public function PendingHitCount() : int
    {
        return pendingHits.Size();
    }
}

// this build's W3Coop version (package/build_package.py checks it against the version it packages)
function CoopVersion() : string
{
    return "0.7.2";
}

// what a puppet keeps of a hit, so the vanilla hit reaction runs (its health is the leader's anyway)
function COOP_FX_DAMAGE() : float
{
    return 0.01;
}

// an attack task (CoopAttackId) whose animation plays on a puppet's slot: nothing of its own comes from its animation's
// events (a spell's does): swings, the troll's swings, charges, the arachas' pull, and throws and spits (their
// projectile comes as a copy anyway)
function CoopSlotSwing(task : string) : bool
{
    var kind : string;

    kind = StrBeforeFirst(task, ":");
    return kind == "CBTTaskAttack" || kind == "CBTTaskTrollAttack" || kind == "CBTTaskCharge" || kind == "CBTTaskArachasPull"
        || kind == "CBTTaskProjectileAttack" || kind == "CBTTaskProjectileAttackWithPrepare" || CoopPhasedAttack(task);
}

// A 3-state attack that runs on its graph alone (its task raises the event, loops, then sets AttackEnd): "event:type"
// for copies to raise the same, or "". Charges, pulls and projectiles stay on the slot (their own Main moves or shoots).
function CoopGraphText(task : CBTTaskAttack) : string
{
    var threeState : CBTTask3StateAttack;

    threeState = (CBTTask3StateAttack)task;
    if(!threeState || !IsNameValid(threeState.raiseEventName) || (CBTTask3StateCharge)task || (CBTTask3StateLightCharge)task
        || (CBTTask3StateProjectileAttack)task || (CBTTaskBiesCharge)task || (CBTTaskBiesHypnotize)task)
    {
        return "";
    }
    return NameToString(threeState.raiseEventName) + ":" + (int)task.attackType;
}

// an attack task in phases (start, loop, end: a troll's rage, a charge's run until the behavior variable ends it): its
// phases play in turn (NextPhase)
function CoopPhasedAttack(task : string) : bool
{
    return StrFindFirst(task, "CBTTask3State") == 0 || StrBeforeFirst(task, ":") == "CBTTaskCharge";
}

// "anim#n" (a loop's n-th restart): the animation
function CoopAnimOf(text : string) : string
{
    if(StrFindFirst(text, "#") >= 0)
    {
        return StrBeforeFirst(text, "#");
    }
    return text;
}

// an animation that can be an attack's: one named so, or anything but moving about (an attack task can start with a run
// or a turn: a katakan's ran first)
function CoopActionAnim(anim : name) : bool
{
    var text : string;

    text = StrLower(NameToString(anim));
    if(StrFindFirst(text, "attack") >= 0)
    {
        return true;
    }
    return StrFindFirst(text, "run") < 0 && StrFindFirst(text, "walk") < 0 && StrFindFirst(text, "strafe") < 0
        && StrFindFirst(text, "turn") < 0 && StrFindFirst(text, "idle") < 0 && StrFindFirst(text, "move") < 0;
}

// players farther apart than this run their own monsters (the leader's world doesn't simulate far away)
function COOP_SHARE_RANGE() : float
{
    return 60.0;
}

// enum events ('RotateEvent': an attacker turns to its target) also name a shared monster's attack animation
@wrapMethod(CActor)
function OnEnumAnimEvent(animEventName : name, variant : SEnumVariant, animEventType : EAnimationEventType, animEventDuration : float,
    animInfo : SAnimationEventAnimInfo)
{
    var coop : r_CoopEnemies;

    coop = CoopEnemiesHere();
    if(coop && animEventType != AET_DurationEnd)
    {
        coop.OnEarlyAnimEvent((CNewNPC)this, animEventName, animInfo);
    }
    return wrappedMethod(animEventName, variant, animEventType, animEventDuration, animInfo);
}

@wrapMethod(CNewNPC)
function OnPreAttackEvent(animEventName : name, animEventType : EAnimationEventType, data : CPreAttackEventData, animInfo : SAnimationEventAnimInfo)
{
    var client : r_MultiplayerClient;

    client = theGame.r_getMultiplayerClient();
    if(client)
    {
        client.getCoopEnemies().OnEnemyAttack(this, animEventType, animInfo);
    }
    return wrappedMethod(animEventName, animEventType, data, animInfo);
}

// status effects a monster shows (an animation or its look), which its copies show too (r_CoopEnemies.ShownEffects)
function CoopShowsEffect(type : EEffectType) : bool
{
    switch(type)
    {
        case EET_Burning :
        case EET_Frozen :
        case EET_Knockdown :
        case EET_HeavyKnockdown :
        case EET_Stagger :
        case EET_LongStagger :
        case EET_Ragdoll :
        case EET_Blindness :
        case EET_Confusion :
        case EET_Hypnotized :
        case EET_Immobilized :
        case EET_Paralyzed :
        case EET_Tangled :
        case EET_PoisonCritical :
        case EET_Poison :
        case EET_Bleeding :
        case EET_Slowdown :
        case EET_SlowdownFrost :
        case EET_SlowdownAxii :
        case EET_SilverDust :
        case EET_AxiiGuardMe :    // Axii's puppet: a copy charmed where it came from is charmed here
            return true;
        default :
            return false;
    }
}

// a puppet's own projectile on a member: it doesn't fly and goes (see MutesShot)
function CoopMutesShot(proj : W3AdvancedProjectile) : bool
{
    var coop : r_CoopEnemies;

    coop = CoopEnemiesHere();
    if(coop && coop.MutesShot(proj))
    {
        coop.projectilesMuted += 1;
        proj.DestroyAfter(0.1);
        return true;
    }
    return false;
}

function CoopProjectileShot(proj : W3AdvancedProjectile, angle : float, speed : float, target : Vector, range : float)
{
    var client : r_MultiplayerClient;

    client = theGame.r_getMultiplayerClient();
    if(client)
    {
        client.getCoopEnemies().OnEnemyProjectile(proj, angle, speed, target, range);
        if(proj.caster == thePlayer)
        {
            client.getCoopEnemies().OnOwnThrow("p", proj.GetReadableName(), proj.GetWorldPosition(), target, angle, speed, range);
        }
    }
}

// where a shot at a bone goes (a crossbow bolt at the targeted monster's torso)
function CoopBoneSpot(target : CEntity, bone : name) : Vector
{
    var index : int;

    index = target.GetBoneIndex(bone);
    if(index < 0)
    {
        return target.GetWorldPosition();
    }
    return MatrixGetTranslation(target.GetBoneWorldMatrixByIndex(index));
}

// this player's bombs fly for the others too (r_CoopEnemies.OnOwnThrow)
@wrapMethod(W3Petard)
function ThrowProjectile(targetPosIn : Vector)
{
    var coop : r_CoopEnemies;

    coop = CoopEnemiesHere();
    if(coop && GetOwner() == thePlayer)
    {
        coop.OnOwnThrow("b", NameToString(GetOwner().GetInventory().GetItemName(itemId)), GetWorldPosition(), targetPosIn, 0, 0, 0);
    }
    wrappedMethod(targetPosIn);
}

@wrapMethod(W3AdvancedProjectile)
function ShootProjectileAtPosition(angle : float, velocity : float, target : Vector, optional range : float, optional collisionGroups : array<name>)
{
    if(CoopMutesShot(this))
    {
        return;
    }
    wrappedMethod(angle, velocity, target, range, collisionGroups);
    CoopProjectileShot(this, angle, velocity, target, range);
}

@wrapMethod(W3AdvancedProjectile)
function ShootProjectileAtNode(angle : float, velocity : float, target : CNode, optional range : float, optional collisionGroups : array<name>)
{
    if(CoopMutesShot(this))
    {
        return;
    }
    wrappedMethod(angle, velocity, target, range, collisionGroups);
    CoopProjectileShot(this, angle, velocity, target.GetWorldPosition(), range);
}

@wrapMethod(W3AdvancedProjectile)
function ShootProjectileAtBone(angle : float, velocity : float, target : CEntity, targetBone : name, optional range : float, optional collisionGroups : array<name>)
{
    if(CoopMutesShot(this))
    {
        return;
    }
    wrappedMethod(angle, velocity, target, targetBone, range, collisionGroups);
    CoopProjectileShot(this, angle, velocity, CoopBoneSpot(target, targetBone), range);
}

@wrapMethod(W3AdvancedProjectile)
function ShootCakeProjectileAtPosition(cakeAngle : float, cakeHeight : float, shootAngle : float, velocity : float, target : Vector, range : float, optional collisionGroups : array<name>)
{
    if(CoopMutesShot(this))
    {
        return;
    }
    wrappedMethod(cakeAngle, cakeHeight, shootAngle, velocity, target, range, collisionGroups);
    CoopProjectileShot(this, shootAngle, velocity, target, range);
}

@wrapMethod(CBTTaskPlayAnimationEventDecorator)
function OnAnimEvent(animEventName : name, animEventType : EAnimationEventType, animInfo : SAnimationEventAnimInfo) : bool
{
    var client : r_MultiplayerClient;
    var attack : CBTTaskAttack;
    var reaction : CBTTaskHitReactionDecorator;

    // attacks and hit reactions are mirrored on their own
    attack = (CBTTaskAttack)this;
    reaction = (CBTTaskHitReactionDecorator)this;
    if(attack)
    {
        client = theGame.r_getMultiplayerClient();
        if(client)
        {
            client.getCoopEnemies().OnAttackAnimEvent(attack, animEventName, animInfo);
        }
    }
    else if(!reaction)
    {
        client = theGame.r_getMultiplayerClient();
        if(client)
        {
            client.getCoopEnemies().OnEnemyMove(this, animInfo);
        }
    }
    return wrappedMethod(animEventName, animEventType, animInfo);
}

// the moves members' copies make themselves ("" for the rest: shots, spells, ...). Monsters' trees often play them
// through the plain decorator (a nekker's dodge does), so then by the animation's name.
function CoopMoveKind(task : CBTTaskPlayAnimationEventDecorator, anim : name) : string
{
    var text : string;

    if((CBTTaskDodge)task)
    {
        return "dodge";
    }
    if((CBTTaskTaunt)task || (CBTTask3StateTaunt)task)
    {
        return "taunt";
    }
    if((CBTTaskJumpBack)task)
    {
        return "jumpback";
    }
    text = StrLower(NameToString(anim));
    // the parry task also raises the guard and plays counter-attacks (those come as attacks)
    if((CBTTaskPerformParry)task)
    {
        if(StrFindFirst(text, "parry") >= 0)
        {
            return "parry";
        }
        return "";
    }
    if(StrFindFirst(text, "dodge") >= 0 || StrFindFirst(text, "evade") >= 0)
    {
        return "dodge";
    }
    if(StrFindFirst(text, "taunt") >= 0)
    {
        return "taunt";
    }
    if(StrFindFirst(text, "jump_back") >= 0 || StrFindFirst(text, "jumpback") >= 0)
    {
        return "jumpback";
    }
    return "";
}

// a taunt's type, else the dodge direction its graph uses
function CoopMoveParam(task : CBTTaskPlayAnimationEventDecorator) : int
{
    var taunt : CBTTaskTaunt;

    taunt = (CBTTaskTaunt)task;
    if(taunt)
    {
        return (int)taunt.tauntType;
    }
    return (int)task.GetNPC().GetBehaviorVariable('DodgeDirection');
}

function CoopEnemiesHere() : r_CoopEnemies
{
    var client : r_MultiplayerClient;

    client = theGame.r_getMultiplayerClient();
    if(client)
    {
        return client.getCoopEnemies();
    }
    return NULL;
}

// A puppet (a member's copy of the leader's monster) dodges, taunts, jumps back and attacks only when the leader's
// monster does (r_CoopEnemies.PlayMove/PlayAttack); everyone else as usual.
function CoopIsPuppet(npc : CNewNPC) : bool
{
    var coop : r_CoopEnemies;

    coop = CoopEnemiesHere();
    if(coop)
    {
        return coop.IsPuppet(npc);
    }
    return false;
}

@wrapMethod(CBTTaskDodge)
function IsAvailable() : bool
{
    if(CoopIsPuppet(GetNPC()))
    {
        // a dodge turned into a counter-attack plays nothing on a puppet (its attacks wait for the leader's monster's)
        interruptTaskToExecuteCounter = false;
        if(!CoopEnemiesHere().PuppetMovePending(GetNPC(), "dodge", false))
        {
            return false;
        }
    }
    return wrappedMethod();
}

// on a warning: a puppet dodges for sure (in the leader's monster's direction) while a mirrored dodge waits, else never
@wrapMethod(CBTTaskDodge)
function Dodge() : bool
{
    var coop : r_CoopEnemies;
    var npc : CNewNPC;

    npc = GetNPC();
    if(!CoopIsPuppet(npc))
    {
        return wrappedMethod();
    }
    coop = CoopEnemiesHere();
    if(!coop.PuppetMovePending(npc, "dodge", true))
    {
        return false;
    }
    dodgeDirection = (EDodgeDirection)Max(0, coop.PuppetMoveParam(npc));
    npc.SetBehaviorVariable('DodgeDirection', (int)dodgeDirection);
    coop.NotePuppetDodge(npc, false, BTNS_Active);
    return true;
}

@wrapMethod(CBTTaskDodge)
function OnActivate() : EBTNodeStatus
{
    var status : EBTNodeStatus;
    var coop : r_CoopEnemies;

    status = wrappedMethod();
    coop = CoopEnemiesHere();
    if(coop)
    {
        coop.NotePuppetDodge(GetNPC(), true, status);
    }
    return status;
}

// a puppet parries when the leader's monster did, for sure then (no chance roll, no counter-attack instead), and
// never by itself
@wrapMethod(CBTTaskPerformParry)
function IsAvailable() : bool
{
    if(CoopIsPuppet(GetNPC()))
    {
        checkParryChance = false;
        interruptTaskToExecuteCounter = false;
        if(!CoopEnemiesHere().PuppetMovePending(GetNPC(), "parry", false))
        {
            GetNPC().SetParryEnabled(false);
            return false;
        }
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskTaunt)
function IsAvailable() : bool
{
    var coop : r_CoopEnemies;
    var param : int;

    if(!CoopIsPuppet(GetNPC()))
    {
        return wrappedMethod();
    }
    coop = CoopEnemiesHere();
    param = coop.PuppetMoveParam(GetNPC());
    return coop.PuppetMovePending(GetNPC(), "taunt", false) && (param < 0 || param == (int)tauntType);
}

@wrapMethod(CBTTaskJumpBack)
function IsAvailable() : bool
{
    if(CoopIsPuppet(GetNPC()))
    {
        return CoopEnemiesHere().PuppetMovePending(GetNPC(), "jumpback", false);
    }
    return wrappedMethod();
}

// the attack data of another player's swing on a member's screen (it warns no one, see MutesSwingsOf)
@wrapMethod(CActor)
function SetAttackData(data : CPreAttackEventData)
{
    var coop : r_CoopEnemies;

    coop = CoopEnemiesHere();
    if(coop && coop.MutesSwingsOf(this))
    {
        if(!IsNameValid(attackActionName))
        {
            attackActionName = data.attackName;
        }
        return;
    }
    wrappedMethod(data);
}

@wrapMethod(CBTTaskAttack)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

// Spaces separate fields on the wire; '*' can't appear in depot paths or appearance names.
function CoopEncode(text : string) : string
{
    if(text == "")
    {
        return "-";
    }
    return StrReplaceAll(text, " ", "*");
}

function CoopDecode(text : string) : string
{
    if(text == "-")
    {
        return "";
    }
    return StrReplaceAll(text, "*", " ");
}

@wrapMethod(W3DamageManagerProcessor)
function ProcessAction(act : W3DamageAction)
{
    var client : r_MultiplayerClient;
    var coop : r_CoopEnemies;

    client = theGame.r_getMultiplayerClient();
    if(client)
    {
        coop = client.getCoopEnemies();
    }
    if(coop && coop.OnBeforeDamage(act))
    {
        return;
    }

    if(coop)
    {
        coop.processingDamage += 1;
    }
    wrappedMethod(act);
    if(coop)
    {
        coop.processingDamage -= 1;
        coop.OnAfterDamage(act);
    }
}

// Damage to a puppet is computed here as usual, sent to the leader, and not applied locally: the leader's
// health comes back in its next snapshot.
@wrapMethod(CNewNPC)
function OnTakeDamage(action : W3DamageAction)
{
    var client : r_MultiplayerClient;
    var coop : r_CoopEnemies;

    client = theGame.r_getMultiplayerClient();
    if(client)
    {
        coop = client.getCoopEnemies();
    }
    if(coop && !coop.applyingHostState && coop.IsPuppet(this))
    {
        coop.OnPuppetDamaged(this, action);
        // a negligible remainder instead of zero keeps the vanilla hit reaction (it needs damage dealt)
        action.SetAllProcessedDamageAs(0);
        action.processedDmg.vitalityDamage = COOP_FX_DAMAGE();
        action.processedDmg.essenceDamage = COOP_FX_DAMAGE();
    }
    else if(coop)
    {
        coop.OnEnemyDamaged(this, action);
    }

    wrappedMethod(action);
}

@wrapMethod(CR4ScriptedHud)
function OnQuestEvent(journalQuest : CJournalQuest)
{
    var client : r_MultiplayerClient;

    client = theGame.r_getMultiplayerClient();
    if(client)
    {
        client.getCoopEnemies().OnJournalChange(journalQuest);
    }
    return wrappedMethod(journalQuest);
}

@wrapMethod(CR4ScriptedHud)
function OnQuestObjectiveEvent(journalQuest : CJournalQuest, journalObjective : CJournalQuestObjective)
{
    var client : r_MultiplayerClient;

    client = theGame.r_getMultiplayerClient();
    if(client)
    {
        client.getCoopEnemies().OnJournalChange(journalQuest);
        client.getCoopEnemies().OnJournalChange(journalObjective);
    }
    return wrappedMethod(journalQuest, journalObjective);
}

// where every reward in the game is paid: a quest's, a scene's, a place discovered
@wrapMethod(CR4Game)
function OnGiveReward(target : CEntity, rewardName : name, rewrd : SReward)
{
    var client : r_MultiplayerClient;

    client = theGame.r_getMultiplayerClient();
    if(client)
    {
        if(client.getCoopEnemies().SkipOwnReward(target, rewardName))
        {
            return true;   // the leader's copy of this very reward was paid here moments ago
        }
        client.getCoopEnemies().OnRewardGiven(target, rewardName);
    }
    return wrappedMethod(target, rewardName, rewrd);
}

// Which attack it is, the same in every copy of a monster: the task's class and attack type (its animation set)
@addMethod(CBTTaskAttack)
function CoopAttackId() : string
{
    return ToString() + ":" + (int)attackType;
}

// true unless a puppet's attack task may not start now (r_CoopEnemies.PuppetAttackAllowed)
// (an attack under way, `running`, goes on: the tree asks again while it runs, and a spell's loop outlasts the window)
function CoopPuppetMayAttack(task : CBTTaskAttack, running : bool) : bool
{
    var coop : r_CoopEnemies;

    coop = CoopEnemiesHere();
    if(!coop || running)
    {
        return true;
    }
    return coop.PuppetAttackAllowed(task);
}

@wrapMethod(CBTTaskAttack)
function OnActivate() : EBTNodeStatus
{
    var status : EBTNodeStatus;
    var coop : r_CoopEnemies;

    coop = CoopEnemiesHere();
    // a puppet's swing the gate holds: human trees start their attack tasks without asking IsAvailable
    if(coop && !coop.PuppetAttackAllowed(this))
    {
        return BTNS_Failed;
    }
    status = wrappedMethod();
    if(coop)
    {
        coop.OnAttackTask(this, true);
    }
    return status;
}

@wrapMethod(CBTTaskAttack)
function OnDeactivate()
{
    var coop : r_CoopEnemies;

    coop = CoopEnemiesHere();
    if(coop)
    {
        coop.OnAttackTask(this, false);
    }
    wrappedMethod();
}

// its hit landed: the effect it plays on the victim then (vanilla plays it whenever one is set)
@wrapMethod(CBTTaskAttack)
function EventDamageInstigated()
{
    var coop : r_CoopEnemies;

    wrappedMethod();
    coop = CoopEnemiesHere();
    if(coop && IsNameValid(fxOnDamageVictim))
    {
        coop.OnVictimFx(GetNPC(), GetCombatTarget(), fxOnDamageVictim);
    }
}

// (every teleport task asks this first, also the decorator and swarm kinds)
@wrapMethod(CBTTaskTeleport)
function IsAvailable() : bool
{
    var coop : r_CoopEnemies;

    coop = CoopEnemiesHere();
    if(coop)
    {
        coop.WatchTeleportFx(this);
    }
    return wrappedMethod();
}

// a tree task playing an effect on its own monster (not on its target, weapon or a component)
@wrapMethod(CBTTaskPlayEffect)
function ProcessEffect()
{
    var coop : r_CoopEnemies;

    wrappedMethod();
    coop = CoopEnemiesHere();
    if(coop && !onTarget && !onActionTarget && !onWeaponItem && !sfxInsteadOfVfx && !playEffectOnComponent)
    {
        coop.WatchNpcFx(GetNPC(), effectName);
    }
}

// effects a task or aura puts straight on an actor, not through a hit (see r_CoopEnemies.OnGhostEffect and
// DropsPuppetEffect)
@wrapMethod(CActor)
function AddEffectCustom(params : SCustomEffectParams) : EEffectInteract
{
    var coop : r_CoopEnemies;
    var result : EEffectInteract;

    coop = CoopEnemiesHere();
    if(coop)
    {
        if(coop.DropsPuppetEffect(this, params.creator))
        {
            return EI_Deny;
        }
        if(HasTag('MPEntity'))
        {
            coop.OnGhostEffect(this, params);
        }
    }
    result = wrappedMethod(params);
    if(coop && (result == EI_Pass || result == EI_Override || result == EI_Cumulate))
    {
        coop.OnOwnDirectEffect(this, params.effectType, params.duration, params.creator);
    }
    return result;
}

@wrapMethod(CActor)
function AddEffectDefault(effectType : EEffectType, creat : CGameplayEntity, optional srcName : string, optional signEffect : bool) : EEffectInteract
{
    var coop : r_CoopEnemies;
    var params : SCustomEffectParams;
    var result : EEffectInteract;

    coop = CoopEnemiesHere();
    if(coop)
    {
        if(coop.DropsPuppetEffect(this, creat))
        {
            return EI_Deny;
        }
        if(HasTag('MPEntity'))
        {
            params.effectType = effectType;
            params.creator = creat;
            params.sourceName = srcName;
            coop.OnGhostEffect(this, params);
        }
    }
    result = wrappedMethod(effectType, creat, srcName, signEffect);
    if(coop && (result == EI_Pass || result == EI_Override || result == EI_Cumulate))
    {
        coop.OnOwnDirectEffect(this, effectType, 0, creat);
    }
    return result;
}

// these attack tasks decide their availability without CBTTaskAttack.IsAvailable

@wrapMethod(CBTTask3StateCharge)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTask3StateLightCharge)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskBiesCharge)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskCastSign)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskCastAard)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskCastIgni)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskCastQuen)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskDettlaffDash)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskIceGiantFallingIcicles)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskMagicFXAttack)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskMagicMeleeAttack)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskPlaySyncAnimAttack)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskProjectileAttack)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskSummonCreatures)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskSummonCreaturesWithLevel)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskThrowBomb)
function IsAvailable() : bool
{
    if(!CoopPuppetMayAttack(this, isActive))
    {
        return false;
    }
    return wrappedMethod();
}

// area spells, counted (OnSpellSpawn)
function CoopSpellSpawn(npc : CNewNPC)
{
    var coop : r_CoopEnemies;

    coop = CoopEnemiesHere();
    if(coop)
    {
        coop.OnSpellSpawn(npc);
    }
}

@wrapMethod(CBTTaskSpawnEntityAttack)
function SpawnEntity()
{
    wrappedMethod();
    CoopSpellSpawn(GetNPC());
}

@wrapMethod(CBTTaskLeshyRootAttack)
function ShootProjectile()
{
    wrappedMethod();
    CoopSpellSpawn(GetNPC());
}

@wrapMethod(CBTTaskElementalDaoStoneSmash)
function OnAnimEvent(animEventName : name, animEventType : EAnimationEventType, animInfo : SAnimationEventAnimInfo) : bool
{
    var res : bool;

    res = wrappedMethod(animEventName, animEventType, animInfo);
    if(animEventName == 'Prepare')
    {
        CoopSpellSpawn(GetNPC());
    }
    return res;
}

@wrapMethod(CBTTaskElementalThrowFire)
function OnAnimEvent(animEventName : name, animEventType : EAnimationEventType, animInfo : SAnimationEventAnimInfo) : bool
{
    var res : bool;

    res = wrappedMethod(animEventName, animEventType, animInfo);
    if(animEventName == 'Prepare')
    {
        CoopSpellSpawn(GetNPC());
    }
    return res;
}

@wrapMethod(CBTTaskSpawnMultipleEntitiesAttack)
function CreateEntity(_SpawnPos : Vector, _Rotation : EulerAngles) : CEntity
{
    var entity : CEntity;

    entity = wrappedMethod(_SpawnPos, _Rotation);
    if(entity)
    {
        CoopSpellSpawn(GetNPC());
    }
    return entity;
}

// an effect entity of a monster's or mage's special (lightning, tornado, ground blast, ...), not an attack task
@wrapMethod(CBTTaskSpawnFXEntity)
function OnDeactivate()
{
    var coop : r_CoopEnemies;

    if(spawned)
    {
        CoopSpellSpawn(GetNPC());
        coop = CoopEnemiesHere();
        if(coop)
        {
            coop.lastFxSpawn = NameToString(resourceName);
        }
    }
    wrappedMethod();
}

@wrapMethod(CBTTaskSpawnFXEntity)
function OnActivate() : EBTNodeStatus
{
    var coop : r_CoopEnemies;

    coop = CoopEnemiesHere();
    if(coop && coop.IsPuppet(GetNPC()))
    {
        coop.puppetFxTasks += 1;
    }
    return wrappedMethod();
}

// projectiles dropped from above get no caster: the monster spawning them stands in meanwhile (ShooterOf)
@wrapMethod(CBTTaskDropProjectilesFromAbove)
function Spawn(position : Vector)
{
    var coop : r_CoopEnemies;

    coop = CoopEnemiesHere();
    if(coop)
    {
        coop.projectileSpawner = GetNPC();
    }
    wrappedMethod(position);
    if(coop)
    {
        coop.projectileSpawner = NULL;
        CoopSpellSpawn(GetNPC());
    }
}

// subclasses (attacks, dodges, taunts, hit reactions, ...) have their own rules: only the plain task is held here
@wrapMethod(CBTTaskPlayAnimationEventDecorator)
function IsAvailable() : bool
{
    var coop : r_CoopEnemies;

    coop = CoopEnemiesHere();
    if(coop && coop.IsPuppet(GetNPC()) && ToString() == "CBTTaskPlayAnimationEventDecorator"
        && !coop.PuppetPlainMoveAllowed(GetNPC()))
    {
        return false;
    }
    return wrappedMethod();
}

@wrapMethod(CBTTaskSpawnMultipleEntities3StateAttack)
function CreateEntity(_SpawnPos : Vector, _Rotation : EulerAngles) : CEntity
{
    var entity : CEntity;

    entity = wrappedMethod(_SpawnPos, _Rotation);
    if(entity)
    {
        CoopSpellSpawn(GetNPC());
    }
    return entity;
}

// the dialogs W3Coop shows (any ids the game's own dialogs don't use)
function W3CoopTravelMessageId() : int
{
    return 731101;
}

function W3CoopPartyMessageId() : int
{
    return 731102;
}

function W3CoopTradeMessageId() : int
{
    return 731103;
}

function W3CoopWaitMessageId() : int
{
    return 731104;
}

@wrapMethod(CR4GuiManager)
function UserDialogCallback(messageId : int, actionId : EUserMessageAction) : void
{
    if(messageId == W3CoopTravelMessageId())
    {
        theGame.r_getMultiplayerClient().getCoopEnemies().OnTravelAnswer(actionId == UMA_Yes);
    }
    if(messageId == W3CoopPartyMessageId())
    {
        theGame.r_getMultiplayerClient().getCoopEnemies().OnPartyAnswer(actionId == UMA_Yes);
    }
    if(messageId == W3CoopTradeMessageId())
    {
        theGame.r_getMultiplayerClient().getCoopEnemies().OnTradeAnswer(actionId == UMA_Yes);
    }
    if(messageId == W3CoopWaitMessageId())
    {
        theGame.r_getMultiplayerClient().getCoopEnemies().OnWaitAnswer(actionId == UMA_Yes);
    }
    wrappedMethod(messageId, actionId);
}
