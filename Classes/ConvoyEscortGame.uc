//=============================================================================
// ConvoyEscortGame
//
// Payload escort for UT2004: team 0 (ATTACK) escorts a giant energy
// convoy across the map to the enemy base; team 1 (DEFEND) must destroy
// it before it arrives. Attackers near the convoy repair it; defenders
// near it slow it down. Best-of-N rounds, endless matchups.
//
// The convoy is a big glowing orb (EscortConvoy) that moves itself along
// a straight route between the two base clusters derived from the map's
// player starts - so ANY map works.
//=============================================================================
class ConvoyEscortGame extends xTeamGame
    config(ConvoyEscortV1);

//------------------------------------------------------------------------------
// Configurable settings (System\ConvoyEscortV1.ini)
//------------------------------------------------------------------------------
var() config int    RoundTimeLimit;     // seconds per round (default 300)
var() config int    RoundsPerMatch;     // best-of-N rounds (default 3)
var() config int    ConvoyHealth;       // convoy HP (default 2000)
var() config float  ConvoySpeed;        // units per second (default 320)
var() config int    RepairRate;         // HP/sec healed by nearby attackers (default 30)
var() config float  RepairRange;        // attacker repair range (default 700)
var() config float  DefenderStopRange;  // defenders slow the convoy inside this (default 600)
var() config float  SlowFactor;         // convoy speed multiplier near defenders (default 0.5)
var() config float  ResultTime;         // seconds to linger on a result (default 5)
var() config float  IntermissionTime;   // seconds between matchups (default 8)

const PHASE_IDLE         = 0;
const PHASE_FIGHT        = 1;
const PHASE_RESULT       = 2;
const PHASE_INTERMISSION = 3;

var int  Phase;
var int  RoundNumber;
var int  MatchupNumber;
var int  RoundWins[2];
var int  TotalWins[2];
var float PhaseClock;
var bool bShowStarted;
var bool bMatchupOver;
var bool bDriverActive;

var array<PlayerStart> StartSpots;
var array<int> ClusterA, ClusterB;
var vector BaseA, BaseB;
var EscortConvoy Convoy;
var bool bAnn75, bAnn50, bAnn25;

//==============================================================================
// Initialization
//==============================================================================

event InitGame(string Options, out string Error)
{
    Super.InitGame(Options, Error);

    RoundTimeLimit = Max(30, GetIntOption(Options, "RoundTimeLimit", default.RoundTimeLimit));
    RoundsPerMatch = Clamp(GetIntOption(Options, "RoundsPerMatch", default.RoundsPerMatch), 1, 9);
    ConvoyHealth   = Max(100, GetIntOption(Options, "ConvoyHealth", default.ConvoyHealth));

    TimeLimit = Clamp(GetIntOption(Options, "TimeLimit", TimeLimit), 0, 480);
    RemainingTime = 60 * TimeLimit;
    if (GameReplicationInfo != None)
        GameReplicationInfo.TimeLimit = TimeLimit;

    MaxLives = 0;
    bForceRespawn = true;
    bWaitForNetPlayers = false;
    MinNetPlayers = 0;

    log("ConvoyEscort: init - round " $ RoundTimeLimit $ "s best of " $ RoundsPerMatch
        $ " convoy " $ ConvoyHealth $ "hp", 'ConvoyEscortV1');
}

function PostBeginPlay()
{
    Super.PostBeginPlay();
    CollectStartSpots();
    ComputeBases();
    if (Role == ROLE_Authority)
    {
        bDriverActive = (Spawn(class'ConvoyEscortDriver') != None);
        if (!bDriverActive)
            log("ConvoyEscort: could not spawn driver", 'ConvoyEscortV1');
    }
}

function CollectStartSpots()
{
    local PlayerStart P;
    StartSpots.Length = 0;
    foreach AllActors(class'PlayerStart', P)
    {
        if (InStr(string(P.Class), "ONSPlayerStart") != -1)
            continue;
        StartSpots[StartSpots.Length] = P;
    }
    if (StartSpots.Length == 0)
        foreach AllActors(class'PlayerStart', P)
            StartSpots[StartSpots.Length] = P;
}

function bool GetBaseClusters(out array<int> CA, out array<int> CB)
{
    local int i, j, bi, bj;
    local float d, best;

    if (StartSpots.Length < 2)
        return false;
    best = -1;
    bi = 0;
    bj = 1;
    for (i = 0; i < StartSpots.Length; i++)
        for (j = i + 1; j < StartSpots.Length; j++)
        {
            d = VSize(StartSpots[i].Location - StartSpots[j].Location);
            if (d > best)
            {
                best = d;
                bi = i;
                bj = j;
            }
        }
    CA.Length = 0;
    CB.Length = 0;
    for (i = 0; i < StartSpots.Length; i++)
    {
        if (i == bi
            || VSize(StartSpots[i].Location - StartSpots[bi].Location)
               <= VSize(StartSpots[i].Location - StartSpots[bj].Location))
            CA[CA.Length] = i;
        else
            CB[CB.Length] = i;
    }
    if (CB.Length == 0)
        CB[CB.Length] = bj;
    return (CA.Length > 0 && CB.Length > 0);
}

function ComputeBases()
{
    local int i;
    if (GetBaseClusters(ClusterA, ClusterB))
    {
        for (i = 0; i < ClusterA.Length; i++)
            BaseA += StartSpots[ClusterA[i]].Location;
        BaseA /= ClusterA.Length;
        for (i = 0; i < ClusterB.Length; i++)
            BaseB += StartSpots[ClusterB[i]].Location;
        BaseB /= ClusterB.Length;
    }
    else
    {
        BaseA = GetLevelCenter() + vect(0, -3000, 0);
        BaseB = GetLevelCenter() + vect(0, 3000, 0);
    }
}

function vector GetLevelCenter()
{
    local int i;
    local vector C;
    if (StartSpots.Length == 0)
        return vect(0, 0, 200);
    for (i = 0; i < StartSpots.Length; i++)
        C += StartSpots[i].Location;
    C /= StartSpots.Length;
    C.Z += 120;
    return C;
}

//==============================================================================
// Show flow
//==============================================================================

function StartMatch()
{
    Super.StartMatch();
    StartShow();
}

function StartShow()
{
    if (bShowStarted)
        return;
    bShowStarted = true;
    Phase = PHASE_IDLE;
    RemainingTime = 60 * TimeLimit;
    if (GameReplicationInfo != None)
        GameReplicationInfo.RemainingTime = RemainingTime;
    StartNewMatchup();
}

function StartNewMatchup()
{
    MatchupNumber++;
    RoundNumber = 1;
    RoundWins[0] = 0;
    RoundWins[1] = 0;
    bMatchupOver = false;
    Broadcast(Self, "MATCHUP " $ MatchupNumber $ ": ATTACKERS ESCORT THE CONVOY - DEFENDERS DESTROY IT!", 'CriticalEvent');
    StartRound();
}

function StartRound()
{
    local int i;
    local vector Dir, P;
    local float Z;

    Phase = PHASE_FIGHT;
    PhaseClock = 0;
    bAnn75 = false;
    bAnn50 = false;
    bAnn25 = false;

    if (Convoy != None)
        Convoy.Destroy();
    Convoy = Spawn(class'EscortConvoy', Self,, BaseA + vect(0, 0, 220));
    if (Convoy == None)
    {
        log("ConvoyEscort: could not spawn convoy!", 'ConvoyEscortV1');
        return;
    }
    Convoy.Health = ConvoyHealth;
    Convoy.HealthMax = ConvoyHealth;

    // Build the route: 9 waypoints in a straight line from base to base.
    Dir = BaseB - BaseA;
    Dir.Z = 0;
    if (VSize(Dir) < 1)
        Dir = vect(0, 1, 0);
    Dir = Normal(Dir);
    Z = 0.5 * (BaseA.Z + BaseB.Z) + 100;
    Convoy.TotalRoute = VSize(BaseB - BaseA);
    Convoy.Waypoints.Length = 0;
    for (i = 1; i <= 9; i++)
    {
        P = BaseA + Dir * (VSize(BaseB - BaseA) * i / 9.0);
        P.Z = Z;
        Convoy.Waypoints[Convoy.Waypoints.Length] = P;
    }
    Convoy.NextWp = 0;
    Convoy.bDestroyed = false;
    Convoy.bArrived = false;
    Convoy.Progress = 0;
    Convoy.StuckTicks = 0;

    Broadcast(Self, "ROUND " $ RoundNumber $ " OF " $ RoundsPerMatch $ ": THE CONVOY IS MOVING - ESCORT IT!", 'CriticalEvent');
    log("ConvoyEscort: round " $ RoundNumber $ " convoy spawned at " $ Convoy.Location, 'ConvoyEscortV1');
}

//==============================================================================
// Convoy hooks (called by EscortConvoy)
//==============================================================================

// Attackers within RepairRange heal the convoy; defenders within
// DefenderStopRange slow it down.
function float GetConvoySpeedScale(EscortConvoy C)
{
    local Controller P;
    local bool bDefenderNear;

    if (C == None)
        return 1.0;
    for (P = Level.ControllerList; P != None; P = P.NextController)
    {
        if (P.Pawn == None || P.Pawn.Health <= 0 || P.Pawn.bDeleteMe)
            continue;
        if (P.PlayerReplicationInfo == None || P.PlayerReplicationInfo.Team == None)
            continue;
        if (P.PlayerReplicationInfo.bOnlySpectator)
            continue;
        if (VSize(P.Pawn.Location - C.Location) > RepairRange)
            continue;
        if (P.PlayerReplicationInfo.Team.TeamIndex == 1)
            bDefenderNear = true;
    }
    if (bDefenderNear)
        return SlowFactor;
    return 1.0;
}

function ConvoyMoved(EscortConvoy C)
{
    local float Pct;

    if (C == None || Phase != PHASE_FIGHT)
        return;
    // repair by nearby attackers (also keeps heal ticking while moving)
    RepairConvoy(C);
    // progress telemetry: log every 10% so test runs can verify movement
    if (C.Progress - C.LastLoggedProgress >= 0.1)
    {
        C.LastLoggedProgress = C.Progress;
        log("ConvoyEscort: convoy progress " $ int(C.Progress * 100) $ "% at " $ C.Location
            $ " (hp " $ int(C.Health) $ "/" $ int(C.HealthMax) $ ")", 'ConvoyEscortV1');
    }
    Pct = C.Health / C.HealthMax;
    if (Pct < 0.25 && !bAnn25)
    {
        bAnn25 = true;
        Broadcast(Self, "THE CONVOY IS AT 25% - IT'S ABOUT TO BREAK!", 'CriticalEvent');
    }
    else if (Pct < 0.5 && !bAnn50)
    {
        bAnn50 = true;
        Broadcast(Self, "THE CONVOY IS AT 50% INTEGRITY!", 'CriticalEvent');
    }
    else if (Pct < 0.75 && !bAnn75)
    {
        bAnn75 = true;
        Broadcast(Self, "THE CONVOY IS AT 75% INTEGRITY!", 'CriticalEvent');
    }
}

function RepairConvoy(EscortConvoy C)
{
    local Controller P;
    local bool bHealing;

    if (C == None || C.Health >= C.HealthMax)
        return;
    for (P = Level.ControllerList; P != None; P = P.NextController)
    {
        if (P.Pawn == None || P.Pawn.Health <= 0 || P.Pawn.bDeleteMe)
            continue;
        if (P.PlayerReplicationInfo == None || P.PlayerReplicationInfo.Team == None)
            continue;
        if (P.PlayerReplicationInfo.Team.TeamIndex != 0)
            continue;
        if (P.PlayerReplicationInfo.bOnlySpectator)
            continue;
        if (VSize(P.Pawn.Location - C.Location) <= RepairRange)
        {
            bHealing = true;
            break;
        }
    }
    if (bHealing)
        C.Health = Min(C.HealthMax, C.Health + RepairRate);
}

function ConvoyDestroyed(EscortConvoy C)
{
    if (Phase != PHASE_FIGHT)
        return;
    Broadcast(Self, "THE CONVOY HAS BEEN DESTROYED!", 'CriticalEvent');
    EndRound(2, false);
}

function ConvoyArrived(EscortConvoy C)
{
    if (Phase != PHASE_FIGHT)
        return;
    Broadcast(Self, "THE CONVOY HAS REACHED THE ENEMY BASE!", 'CriticalEvent');
    EndRound(1, false);
}

//==============================================================================
// Per-second supervision (driven by ConvoyEscortDriver)
//==============================================================================

function RoundTick()
{
    local int W;

    if (Phase == PHASE_FIGHT)
    {
        PhaseClock = PhaseClock + 1.0;
        if (Convoy == None || Convoy.bDestroyed)
        {
            EndRound(2, false);
            return;
        }
        if (Convoy.bArrived)
        {
            EndRound(1, false);
            return;
        }
        if (RoundTimeLimit > 0 && PhaseClock >= RoundTimeLimit)
        {
            // most progress wins
            if (Convoy.Progress > 0.5)
                W = 1;
            else if (Convoy.Progress < 0.5)
                W = 2;
            else
                W = 0;
            EndRound(W, true);
        }
    }
    else if (Phase == PHASE_RESULT)
    {
        PhaseClock = PhaseClock + 1.0;
        if (PhaseClock >= ResultTime)
        {
            if (bMatchupOver)
            {
                Phase = PHASE_INTERMISSION;
                PhaseClock = 0;
                Broadcast(Self, "MATCHUP " $ MatchupNumber $ " FINAL: " $ RoundWins[0] $ "-" $ RoundWins[1], 'CriticalEvent');
            }
            else
                StartRound();
        }
    }
    else if (Phase == PHASE_INTERMISSION)
    {
        PhaseClock = PhaseClock + 1.0;
        if (PhaseClock >= IntermissionTime)
            StartNewMatchup();
    }
}

function int GetTeamOfPawn(Pawn P)
{
    if (P == None || P.Controller == None || P.Controller.PlayerReplicationInfo == None
        || P.Controller.PlayerReplicationInfo.Team == None)
        return -1;
    return P.Controller.PlayerReplicationInfo.Team.TeamIndex;
}

//==============================================================================
// Spawning
//==============================================================================

function RestartPlayer(Controller aPlayer)
{
    Super.RestartPlayer(aPlayer);
}

function NavigationPoint FindPlayerStart(Controller Player, optional byte InTeam, optional string incomingName)
{
    local int Team, i;

    if (Player != None && Player.PlayerReplicationInfo != None && Player.PlayerReplicationInfo.Team != None)
        Team = Player.PlayerReplicationInfo.Team.TeamIndex;
    else
        Team = InTeam;

    if (Team == 0 && ClusterA.Length > 0)
    {
        i = Rand(ClusterA.Length);
        return StartSpots[ClusterA[i]];
    }
    if (Team == 1 && ClusterB.Length > 0)
    {
        i = Rand(ClusterB.Length);
        return StartSpots[ClusterB[i]];
    }
    return Super.FindPlayerStart(Player, InTeam, incomingName);
}

//==============================================================================
// Round flow
//==============================================================================

function EndRound(int Winner, optional bool bTimedOut)
{
    local string Msg;

    if (Phase != PHASE_FIGHT)
        return;
    Phase = PHASE_RESULT;
    PhaseClock = 0;

    if (Winner == 0)
        Msg = "ROUND " $ RoundNumber $ " IS A DRAW!";
    else
    {
        RoundWins[Winner - 1]++;
        TotalWins[Winner - 1]++;
        if (bTimedOut)
            Msg = "TIME! ROUND " $ RoundNumber $ " GOES TO " $ GetArmyName(Winner) $ " ON PROGRESS!";
        else
            Msg = GetArmyName(Winner) $ " WINS ROUND " $ RoundNumber $ "!";
    }
    Broadcast(Self, Msg, 'CriticalEvent');
    Broadcast(Self, "MATCH SCORE: " $ RoundWins[0] $ "-" $ RoundWins[1], 'CriticalEvent');
    log("ConvoyEscort: round " $ RoundNumber $ " -> winner " $ Winner, 'ConvoyEscortV1');

    RoundNumber++;
    if (RoundWins[0] > RoundsPerMatch / 2 || RoundWins[1] > RoundsPerMatch / 2)
        bMatchupOver = true;
}

function string GetArmyName(int Army)
{
    if (Army == 2)
        return "DEFENDERS";
    return "ATTACKERS";
}

defaultproperties
{
     GameName="Convoy Escort"
     Description="Payload escort: attackers push the convoy across the map while defenders try to destroy it. Repair it, slow it down, best of three!"
     Acronym="CVE"
     MapPrefix="ONS"
     MapListType="ConvoyEscortV1.MapListConvoyEscort"
     HUDType="XInterface.HudCTeamDeathMatch"

     RoundTimeLimit=300
     RoundsPerMatch=3
     ConvoyHealth=2000
     ConvoySpeed=320.000000
     RepairRate=30
     RepairRange=700.000000
     DefenderStopRange=600.000000
     SlowFactor=0.500000
     ResultTime=5.000000
     IntermissionTime=8.000000
     bBalanceTeams=True
     bPlayersBalanceTeams=True
}
