//=============================================================================
// EscortConvoy
// The payload: a big glowing energy orb that drives itself along a route
// of waypoints between the bases. Defenders shoot it (TakeDamage), nearby
// attackers repair it (game-side), nearby defenders slow it (game-side).
//=============================================================================
class EscortConvoy extends Actor;

var float Health;
var float HealthMax;
var bool bDestroyed;
var bool bArrived;
var array<vector> Waypoints;
var int NextWp;
var float TotalRoute;
var float Progress;        // 0..1
var int StuckTicks;
var vector LastPos;

simulated function PostBeginPlay()
{
    Super.PostBeginPlay();
    if (Role == ROLE_Authority)
        SetTimer(0.25, true);
}

function Timer()
{
    if (bDestroyed || bArrived)
        return;
    MoveAlong();
}

function MoveAlong()
{
    local vector D, Step, TryStep;
    local float Speed;
    local ConvoyEscortGame G;

    G = ConvoyEscortGame(Level.Game);
    if (G == None)
        return;
    if (Waypoints.Length == 0)
        return;

    // Reached the current waypoint?
    D = Waypoints[NextWp] - Location;
    D.Z = 0;
    if (VSize(D) < 260)
    {
        NextWp++;
        if (NextWp >= Waypoints.Length)
        {
            bArrived = true;
            Progress = 1.0;
            G.ConvoyArrived(self);
            return;
        }
        D = Waypoints[NextWp] - Location;
        D.Z = 0;
    }

    Speed = G.GetConvoySpeedScale(self) * ConvoyEscortGame(Level.Game).ConvoySpeed;
    Step = Normal(D) * (Speed * 0.25);

    if (Move(Step))
    {
        StuckTicks = 0;
    }
    else
    {
        TryStep = Step + vect(0, 0, 70);
        if (Move(TryStep))
            StuckTicks = 0;
        else
        {
            TryStep = Step - vect(0, 0, 50);
            if (Move(TryStep))
                StuckTicks = 0;
            else
            {
                StuckTicks++;
                if (StuckTicks >= 6)
                {
                    // jammed - nudge through (up and forward)
                    StuckTicks = 0;
                    SetLocation(Location + Step + vect(0, 0, 90));
                }
            }
        }
    }

    if (TotalRoute > 1)
        Progress = 1.0 - (VSize(Waypoints[Waypoints.Length - 1] - Location) / TotalRoute);
    if (Progress < 0)
        Progress = 0;
    if (Progress > 1)
        Progress = 1;
    G.ConvoyMoved(self);
}

function TakeDamage(int Damage, Pawn instigatedBy, vector hitlocation, vector momentum, class<DamageType> damageType)
{
    local int T;
    local ConvoyEscortGame G;

    if (bDestroyed || bArrived || Damage <= 0)
        return;
    G = ConvoyEscortGame(Level.Game);
    if (G == None)
        return;
    // Attackers' fire passes through their own payload.
    T = G.GetTeamOfPawn(instigatedBy);
    if (T == 0)
        return;
    Health -= Damage;
    if (Health <= 0)
    {
        Health = 0;
        bDestroyed = true;
        G.ConvoyDestroyed(self);
    }
}

defaultproperties
{
     bCollideWorld=True
     bCollideActors=True
     bBlockActors=True
     bProjTarget=True
     bNetTemporary=False
     DrawType=DT_Sprite
     Texture=Texture'Engine.WhiteTexture'
     DrawScale=2.500000
     ScaleGlow=2.000000
     bUnlit=True
     AmbientGlow=200
     CollisionRadius=130.000000
     CollisionHeight=140.000000
     LightType=LT_Steady
     LightBrightness=190
     LightHue=85
     LightSaturation=180
     LightRadius=240.000000
     RemoteRole=ROLE_SimulatedProxy
}
