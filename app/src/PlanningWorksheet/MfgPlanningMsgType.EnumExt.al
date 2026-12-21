namespace Origo.Bifrost.Manufacturing;

using Origo.Bifrost;

/// <summary>Registers production-only planning worksheet carry out.</summary>
enumextension 10077122 "Mfg Planning MsgType ori" extends "Message Type ori"
{
    /// <summary>Carries out accepted production suggestions after count confirmation.</summary>
    value(10077118; "Manufacturing.PlanningWorksheet.CarryOut")
    {
        Caption = 'Carry out production planning', Comment = 'is-IS=Framfylgja framleiðsluáætlun';
        Implementation = "Msg Interface ori" = "Mfg Planning Impl ori",
                         "Msg Discovery ori" = "Mfg Planning Impl ori",
                         "Msg Contract ori" = "Mfg Planning Impl ori";
    }
}
