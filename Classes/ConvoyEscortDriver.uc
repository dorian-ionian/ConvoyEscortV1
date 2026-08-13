//=============================================================================
// ConvoyEscortDriver
// A dedicated 1s timer actor that drives the match independently of the
// game's state machine, and force-starts it when the stock PendingMatch
// never does (e.g. zero humans on a dedicated server).
//=============================================================================
class ConvoyEscortDriver extends Info;

var ConvoyEscortGame Game;
var int StartupClock;
var bool bForcedStart;

simulated function PostBeginPlay()
{
    Super.PostBeginPlay();
    if (Role == ROLE_Authority)
        SetTimer(1.0, true);
}

function Timer()
{
    if (Game == None)
    {
        Game = ConvoyEscortGame(Level.Game);
        if (Game == None)
            return;
    }

    if (!bForcedStart)
    {
        if (Game.bShowStarted)
            bForcedStart = true;
        else
        {
            StartupClock++;
            if (StartupClock >= 8)
            {
                bForcedStart = true;
                log("ConvoyEscortDriver: forcing match start", 'ConvoyEscortV1');
                Game.StartMatch();
            }
        }
    }

    Game.RoundTick();
}

defaultproperties
{
}
