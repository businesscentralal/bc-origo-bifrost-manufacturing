namespace Origo.Bifrost.Manufacturing;

using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Posting;
using Microsoft.Manufacturing.Capacity;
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
        PostBatch(Rec, TempBuffer);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure PostBatch(var Argument: Record "Message Argument ori"; var TempBuffer: Record "Item Journal Line" temporary)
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
        Journal.FindFirst();
        Post.SetSuppressCommit(true);
        Post.Run(Journal);
        // Only this request's transient template, batch and any native balancing line are removed.
        Journal.DeleteAll(true);
        Batch.Delete(true);
        JournalTemplate.Delete(true);
        Entry.SetFilter("Entry No.", '>%1', BeforeEntry);
        Result.Add('status', 'Success');
        Result.Add('postedLines', TempBuffer.Count());
        Result.Add('capacityEntriesPosted', Entry.Count());
        Result.Add('lines', Rows);
        Argument.SetResponseJson(Result);
        Argument."Content Type" := Argument.GetContentTypeJson();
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
