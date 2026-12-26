namespace Origo.Bifrost.Manufacturing;

using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Posting;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Origo.Bifrost;

/// <summary>Posts one isolated capacity batch through native BC in a single rollback boundary.</summary>
codeunit 10077130 "Mfg Capacity Post Proc ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    var
        TempBuffer: Record "Item Journal Line" temporary;
        Request: Codeunit "Mfg Capacity Post Request ori";
        Context: Codeunit "Mfg Write Context ori";
        ChangedLbl: Label 'The capacity line count changed before posting.', Comment = 'is-IS=Fjöldi afkastalína breyttist fyrir bókun.';
    begin
        if not Request.Prepare(Rec, TempBuffer) then
            exit;
        if TempBuffer.Count() <> Context.GetCapacityCount() then
            Error(ChangedLbl);
        if not Request.Confirm(Rec, TempBuffer.Count()) then
            exit;
        LockOrders(TempBuffer);
        PostBatch(Rec, Request, TempBuffer);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure PostBatch(var Argument: Record "Message Argument ori"; Request: Codeunit "Mfg Capacity Post Request ori"; var TempBuffer: Record "Item Journal Line" temporary)
    var
        JournalTemplate: Record "Item Journal Template";
        Batch: Record "Item Journal Batch";
        Journal: Record "Item Journal Line";
        Entry: Record "Capacity Ledger Entry";
        Post: Codeunit "Item Jnl.-Post Batch";
        Result: JsonObject;
        Rows: JsonArray;
        Row: JsonObject;
        BeforeEntry: Integer;
        MatchingEntryNo: Integer;
        MatchingIndex: Integer;
        DocumentNo: Code[20];
    begin
        JournalTemplate.Name := CopyStr(DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, 10);
        JournalTemplate.Validate(Type, JournalTemplate.Type::Capacity);
        JournalTemplate.Insert(true);
        Batch."Journal Template Name" := JournalTemplate.Name;
        Batch.Name := JournalTemplate.Name;
        Batch.Insert(true);
        DocumentNo := CopyStr(DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, 20);
        TempBuffer.FindSet();
        repeat
            BuildLine(TempBuffer, Batch, DocumentNo, Journal);
            Clear(Row);
            Row.Add('lineIndex', TempBuffer."Line No." div 10000 - 1);
            Row.Add('no', TempBuffer."No.");
            Row.Add('capacityUnitOfMeasure', TempBuffer."Cap. Unit of Measure Code");
            Row.Add('documentNo', Journal."Document No.");
            Row.Add('postingDate', Format(Journal."Posting Date", 0, 9));
            Rows.Add(Row);
        until TempBuffer.Next() = 0;
        Entry.LockTable();
        if Entry.FindLast() then
            BeforeEntry := Entry."Entry No.";
        Journal.SetRange("Journal Template Name", Batch."Journal Template Name");
        Journal.SetRange("Journal Batch Name", Batch.Name);
        if FindPostedRepeat(Journal, TempBuffer, Request.GetRepeatAfterEntryNo(), MatchingIndex, MatchingEntryNo) then begin
            DeleteBatch(Journal, Batch, JournalTemplate);
            Request.RefuseRepeat(Argument, MatchingIndex, MatchingEntryNo);
            exit;
        end;
        Journal.FindFirst();
        Post.SetSuppressCommit(true);
        Post.Run(Journal);
        DeleteBatch(Journal, Batch, JournalTemplate);
        Entry.SetFilter("Entry No.", '>%1', BeforeEntry);
        Result.Add('status', 'Success');
        Result.Add('postedLines', TempBuffer.Count());
        Result.Add('capacityEntriesPosted', Entry.Count());
        Result.Add('lines', Rows);
        Argument.SetResponseJson(Result);
        Argument."Content Type" := Argument.GetContentTypeJson();
    end;

    local procedure LockOrders(var TempBuffer: Record "Item Journal Line" temporary)
    var
        Order: Record "Production Order";
        TempOrder: Record "Production Order" temporary;
    begin
        // The order row exists before the first posting, so simultaneous first requests wait here. Ascending order numbers avoid deadlocks.
        TempBuffer.FindSet();
        repeat
            TempOrder.Status := TempOrder.Status::Released;
            TempOrder."No." := TempBuffer."Order No.";
            if TempOrder.Insert(false) then;
        until TempBuffer.Next() = 0;
        Order.LockTable();
        Order.SetLoadFields("No.");
        TempOrder.FindSet();
        repeat
            Order.Get(TempOrder.Status, TempOrder."No.");
        until TempOrder.Next() = 0;
    end;

    local procedure FindPostedRepeat(var Journal: Record "Item Journal Line"; var TempBuffer: Record "Item Journal Line" temporary; RepeatAfterEntryNo: Integer; var MatchingIndex: Integer; var MatchingEntryNo: Integer): Boolean
    var
        Entry: Record "Capacity Ledger Entry";
    begin
        Journal.FindSet();
        repeat
            TempBuffer.Get('', '', Journal."Line No.");
            SetRepeatFilters(Entry, Journal, TempBuffer."Document No.", RepeatAfterEntryNo);
            if Entry.FindLast() then begin
                if MatchingEntryNo = 0 then
                    MatchingIndex := Journal."Line No." div 10000 - 1;
                if Entry."Entry No." > MatchingEntryNo then
                    MatchingEntryNo := Entry."Entry No.";
            end;
        until Journal.Next() = 0;
        exit(MatchingEntryNo <> 0);
    end;

    local procedure SetRepeatFilters(var Entry: Record "Capacity Ledger Entry"; Journal: Record "Item Journal Line"; RequestedDocumentNo: Code[20]; RepeatAfterEntryNo: Integer)
    begin
        Entry.Reset();
        Entry.SetLoadFields("Entry No.");
        Entry.SetFilter("Entry No.", '>%1', RepeatAfterEntryNo);
        Entry.SetRange("Order Type", Journal."Order Type");
        Entry.SetRange("Order No.", Journal."Order No.");
        Entry.SetRange("Order Line No.", Journal."Order Line No.");
        Entry.SetRange("Routing Reference No.", Journal."Routing Reference No.");
        Entry.SetRange("Operation No.", Journal."Operation No.");
        Entry.SetRange(Type, Journal.Type);
        Entry.SetRange("No.", Journal."No.");
        Entry.SetRange("Posting Date", Journal."Posting Date");
        // Native posting stores the journal's base values. One line can create a stop and a run entry with equal values.
        Entry.SetRange("Setup Time", Journal."Setup Time (Base)");
        Entry.SetRange("Run Time", Journal."Run Time (Base)");
        Entry.SetRange("Stop Time", Journal."Stop Time (Base)");
        Entry.SetRange("Scrap Quantity", Journal."Scrap Quantity (Base)");
        Entry.SetRange("Output Quantity", 0);
        Entry.SetRange("Stop Code", Journal."Stop Code");
        Entry.SetRange(Reversed, false);
        Entry.SetRange("Reversed Entry No.", 0);
        // A generated document number differs on every call and is not compared.
        if RequestedDocumentNo <> '' then
            Entry.SetRange("Document No.", RequestedDocumentNo);
    end;

    local procedure DeleteBatch(var Journal: Record "Item Journal Line"; var Batch: Record "Item Journal Batch"; var JournalTemplate: Record "Item Journal Template")
    begin
        // Only this request's transient template, batch and any native balancing line are removed.
        Journal.DeleteAll(true);
        Batch.Delete(true);
        JournalTemplate.Delete(true);
    end;

    local procedure BuildLine(TempBuffer: Record "Item Journal Line" temporary; Batch: Record "Item Journal Batch"; DocumentNo: Code[20]; var Journal: Record "Item Journal Line")
    begin
        Journal.Init();
        Journal."Journal Template Name" := Batch."Journal Template Name";
        Journal."Journal Batch Name" := Batch.Name;
        Journal."Line No." := TempBuffer."Line No.";
        Journal.Validate("Posting Date", TempBuffer."Posting Date");
        Journal.Validate("Entry Type", Journal."Entry Type"::Output);
        Journal.Validate(Type, TempBuffer.Type);
        if TempBuffer."Order No." <> '' then begin
            Journal.Validate("Order Type", Journal."Order Type"::Production);
            Journal.Validate("Order No.", TempBuffer."Order No.");
            Journal.Validate("Order Line No.", TempBuffer."Order Line No.");
            Journal.Validate("Item No.", TempBuffer."Item No.");
            Journal."Routing No." := TempBuffer."Routing No.";
            Journal."Routing Reference No." := TempBuffer."Routing Reference No.";
            Journal.Validate("Operation No.", TempBuffer."Operation No.");
        end;
        Journal.Validate("No.", TempBuffer."No.");
        Journal.Validate("Cap. Unit of Measure Code", TempBuffer."Cap. Unit of Measure Code");
        Journal.Validate("Setup Time", TempBuffer."Setup Time");
        Journal.Validate("Run Time", TempBuffer."Run Time");
        Journal.Validate("Stop Time", TempBuffer."Stop Time");
        Journal.Validate("Scrap Quantity", TempBuffer."Scrap Quantity");
        Journal.Validate("Stop Code", TempBuffer."Stop Code");
        if TempBuffer."Document No." <> '' then
            DocumentNo := TempBuffer."Document No.";
        Journal."Document No." := DocumentNo;
        Journal.Insert(true);
    end;
}
