namespace Origo.Bifrost.Manufacturing;

using Origo.Bifrost;

/// <summary>Registers Manufacturing.ProductionOrder.Print.</summary>
enumextension 10077456 "Mfg Print MsgType ori" extends "Message Type ori"
{
    value(10077455; "Manufacturing.ProductionOrder.Print")
    {
        Caption = 'Manufacturing.ProductionOrder.Print', Locked = true;
        Implementation = "Msg Interface ori" = "Prod Order Print Impl ori", "Msg Discovery ori" = "Prod Order Print Impl ori", "Msg Contract ori" = "Prod Order Print Impl ori";
    }
}
