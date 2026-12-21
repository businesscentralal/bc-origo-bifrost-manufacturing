namespace Origo.Bifrost.Manufacturing;

using Origo.Bifrost;

/// <summary>Registers capacity planning reads.</summary>
enumextension 10077126 "Mfg Capacity MsgType ori" extends "Message Type ori"
{
    /// <summary>Read capacity and demand of a work or machine center by period.</summary>
    value(10077123; "Manufacturing.CapacityLoad.Get")
    {
        Caption = 'Manufacturing.CapacityLoad.Get', Locked = true;
        Implementation = "Msg Interface ori" = "Mfg Capacity Load Impl ori", "Msg Discovery ori" = "Mfg Capacity Load Impl ori", "Msg Contract ori" = "Mfg Capacity Load Impl ori";
    }
}
