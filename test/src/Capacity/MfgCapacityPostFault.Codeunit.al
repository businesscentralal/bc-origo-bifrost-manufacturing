namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Posting;

/// <summary>Manual fixture-scoped failure after native capacity insertion on the second line.</summary>
codeunit 97675 "Mfg Capacity Post Fault ori"
{
    EventSubscriberInstance = Manual;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Mfg. Item Jnl.-Post Line", OnPostOutputOnAfterInsertCapLedgEntry, '', false, false)]
    local procedure FailSecondNativeLine(ItemJournalLine: Record "Item Journal Line"; var SkipPost: Boolean)
    begin
        if (ItemJournalLine."Work Center No." = 'X30CAPT') and (ItemJournalLine."Line No." = 20000) then
            Error('Injected capacity posting-stage rollback failure');
    end;
}
