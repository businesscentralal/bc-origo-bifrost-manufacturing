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
    /// <summary>Post capacity time with native validation and an exact confirmation count.</summary>
    value(10077128; "Manufacturing.CapacityJournal.Post")
    {
        Caption = 'Manufacturing.CapacityJournal.Post', Locked = true;
        Implementation = "Msg Interface ori" = "Mfg Capacity Post Impl ori", "Msg Discovery ori" = "Mfg Capacity Post Impl ori", "Msg Contract ori" = "Mfg Capacity Post Impl ori", "Msg Confirm ori" = "Mfg Capacity Post Impl ori";
    }
    /// <summary>Recalculate work or machine center calendar entries for a date range with the native calculation.</summary>
    value(10077132; "Manufacturing.CapacityCalendar.Calculate")
    {
        Caption = 'Manufacturing.CapacityCalendar.Calculate', Locked = true;
        Implementation = "Msg Interface ori" = "Mfg Capacity Calc Impl ori", "Msg Discovery ori" = "Mfg Capacity Calc Impl ori", "Msg Contract ori" = "Mfg Capacity Calc Impl ori";
    }
}
