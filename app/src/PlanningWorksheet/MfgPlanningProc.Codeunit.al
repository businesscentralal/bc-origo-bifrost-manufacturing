namespace Origo.Bifrost.Manufacturing;

using Microsoft.Foundation.Navigate;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Tracking;
using Microsoft.Manufacturing.Document;
using Origo.Bifrost;

/// <summary>Revalidates all selected lines and runs no-UI native production primitives within one rollback boundary.</summary>
codeunit 10077120 "Mfg Planning Proc ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    begin
        CarryOut(Rec);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure CarryOut(var Argument: Record "Message Argument ori")
    var
        TempEligible: Record "Requisition Line" temporary;
        Line: Record "Requisition Line";
        Order: Record "Production Order";
        OrderLine: Record "Prod. Order Line";
        Reservation: Record "Reservation Entry";
        TempDocuments: Record "Document Entry" temporary;
        Native: Codeunit "Mfg. Carry Out Action";
        Plan: Codeunit "Mfg Planning Plan ori";
        Context: Codeunit "Mfg Write Context ori";
        Gate: Codeunit "Mfg Write Check ori";
        Response: JsonObject;
        Entry: JsonObject;
        Before: JsonObject;
        Created: JsonArray;
        Changed: JsonArray;
        Skipped: JsonArray;
        NewStatus: Enum "Planning Create Prod. Order";
        ChangedLbl: Label 'The eligible worksheet selection changed. Review it and confirm again.', Comment = 'is-IS=Val gildra vinnublaðslína breyttist. Farðu yfir það og staðfestu aftur.';
        NativeLbl: Label 'Business Central could not apply the production suggestion. Nothing was changed.', Comment = 'is-IS=Business Central gat ekki framfylgt framleiðslutillögunni. Engu var breytt.';
        NextLbl: Label 'Review the production orders. Use Inventory.PlanningWorksheet.CarryOut for remaining purchase, transfer and assembly suggestions.', Comment = 'is-IS=Farðu yfir framleiðslupantanirnar. Notaðu Inventory.PlanningWorksheet.CarryOut fyrir eftirstandandi innkaupa-, flutnings- og samsetningartillögur.';
    begin
        Gate.AssertCanWrite('Manufacturing.PlanningWorksheet.CarryOut');
        Line.LockTable();
        Order.LockTable();
        OrderLine.LockTable();
        if not Plan.ReadPlan(Argument, TempEligible, Skipped, NewStatus) then
            exit;
        if TempEligible.Count() <> Context.GetPlanningCount() then
            Error(ChangedLbl);
        TempEligible.FindSet();
        repeat
            Line.Get(TempEligible."Worksheet Template Name", TempEligible."Journal Batch Name", TempEligible."Line No.");
            Clear(Entry);
            Entry.Add('lineNo', Line."Line No.");
            if Line."Action Message" = Line."Action Message"::New then begin
                Native.InsertProductionOrder(Line, NewStatus, TempDocuments);
                                Order.Get(TempDocuments."Document Type", TempDocuments."Document No.");
                Entry := OrderSnapshot(Order);
                Entry.Add('lineNo', Line."Line No.");
                Created.Add(Entry);
            end else begin
                Order.Get(Line."Ref. Order Status", Line."Ref. Order No.");
                Before := OrderSnapshot(Order);
                if not Native.ProdOrderChgAndReshedule(Line) then
                    Error(NativeLbl);
                Order.Get(Line."Ref. Order Status", Line."Ref. Order No.");
                Entry.Add('no', Order."No.");
                Entry.Add('before', Before);
                Entry.Add('after', OrderSnapshot(Order));
                Changed.Add(Entry);
            end;
            Line.SetReservationFilters(Reservation);
            Reservation.DeleteAll(true);
            Line.BlockDynamicTracking(true);
            Line.BlockDynamicTrackingOnComp(true);
            Line.Delete(true);
        until TempEligible.Next() = 0;
        Response.Add('status', 'Success');
        Response.Add('createdOrders', Created);
        Response.Add('changedOrders', Changed);
        Response.Add('skipped', Skipped);
        Response.Add('carriedOutCount', TempEligible.Count());
        Response.Add('nextStep', NextLbl);
        Argument.SetResponseJson(Response);
    end;

    local procedure OrderSnapshot(Order: Record "Production Order"): JsonObject
    var
        Lookup: Codeunit "Mfg Prod Order Lookup ori";
        Snapshot: JsonObject;
    begin
        Snapshot.Add('no', Order."No.");
        Snapshot.Add('status', Lookup.StatusName(Order.Status));
        Snapshot.Add('itemNo', Order."Source No.");
        Snapshot.Add('quantity', Order.Quantity);
        Snapshot.Add('dueDate', Format(Order."Due Date", 0, 9));
        Snapshot.Add('startingDate', Format(Order."Starting Date", 0, 9));
        Snapshot.Add('endingDate', Format(Order."Ending Date", 0, 9));
        exit(Snapshot);
    end;
}
