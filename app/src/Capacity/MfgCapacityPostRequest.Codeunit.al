namespace Origo.Bifrost.Manufacturing;

using Microsoft.Inventory.Journal;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;

/// <summary>Validates the complete capacity journal request before any journal or ledger write.</summary>
codeunit 10077129 "Mfg Capacity Post Request ori"
{
    Access = Internal;

    var
        Reader: Codeunit "Mfg Capacity Request ori";
        Index: Integer;
        RepeatAfterEntryNo: Integer;
        InvalidLbl: Label 'Invalid value for %1.', Comment = '%1 = parameter, is-IS=Ógilt gildi fyrir %1.';
        MissingLbl: Label '%1 is required.', Comment = '%1 = parameter, is-IS=%1 er áskilið.';
        UnknownLbl: Label 'Unknown parameter %1.', Comment = '%1 = parameter, is-IS=Óþekkt færibreyta %1.';
        LineLbl: Label 'Line %1: %2', Comment = '%1 = line index, %2 = refusal, is-IS=Lína %1: %2';
        FormatNextLbl: Label 'Use the parameters and formats documented by describe_message_type.', Comment = 'is-IS=Notaðu færibreytur og snið sem describe_message_type lýsir.';
        LinkedLbl: Label 'This message type posts only lines linked to a Released production order, stop-time-only lines included.', Comment = 'is-IS=Þessi skilaboðategund bókar aðeins línur sem tengjast útgefinni framleiðslupöntun. Það á einnig við um línur sem innihalda aðeins stöðvunartíma.';
        LinkedNextLbl: Label 'Send prodOrderNo and operationNo for a Released order, or use Manufacturing.ProductionJournal.Post.', Comment = 'is-IS=Sendu prodOrderNo og operationNo fyrir útgefna pöntun eða notaðu Manufacturing.ProductionJournal.Post.';
        NotFoundLbl: Label 'The production order, operation or stop code was not found.', Comment = 'is-IS=Framleiðslupöntunin, aðgerðin eða stöðvunarkóðinn fannst ekki.';
        ReleasedLbl: Label 'The production order must be Released and the operation must belong to the selected center.', Comment = 'is-IS=Framleiðslupöntunin verður að vera útgefin og aðgerðin verður að tilheyra valinni stöð.';
        AmbiguousLbl: Label 'The operation matches more than one routing reference.', Comment = 'is-IS=Aðgerðin samsvarar fleiri en einni leiðartilvísun.';
        ReferenceNextLbl: Label 'Read the order routing and supply routingReferenceNo to select one operation at this center.', Comment = 'is-IS=Lestu leið pöntunarinnar og sendu routingReferenceNo til að velja eina aðgerð á þessari stöð.';
        PermissionLbl: Label 'Manufacturing write and posting permissions are required.', Comment = 'is-IS=Skrif- og bókunarheimildir framleiðslu eru áskildar.';
        PermissionNextLbl: Label 'Ask an administrator for BIFROST Mfg ori and BIFROST MfgPost ori.', Comment = 'is-IS=Biddu kerfisstjóra um BIFROST Mfg ori og BIFROST MfgPost ori.';
        CountLbl: Label 'Confirm %1 capacity journal lines with expectedCount.', Comment = '%1 = line count, is-IS=Staðfestu %1 afkastabókarlínur með expectedCount.';
        CountNextLbl: Label 'Send the same request with expectedCount equal to %1.', Comment = '%1 = count, is-IS=Sendu sömu beiðni með expectedCount jafnt og %1.';

    /// <summary>Returns normalized temporary lines; every refusal is indexed and precedes business writes.</summary>
    internal procedure Prepare(var Argument: Record "Message Argument ori"; var TempBuffer: Record "Item Journal Line" temporary): Boolean
    var
        Gate: Record "Mfg Write Gate ori";
        PostingGate: Codeunit "Mfg Posting Gate ori";
        Request: JsonObject;
        Lines: JsonArray;
        Token: JsonToken;
        KeyName: Text;
    begin
        Index := -1;
        TempBuffer.Reset();
        TempBuffer.DeleteAll();
        if not Gate.WritePermission() then
            exit(Fail(Argument, "Bifrost Error Code ori"::PermissionDenied, PermissionLbl, '', PermissionNextLbl));
        if not PostingGate.AssertCanPost(Argument) then
            exit(false);
        Request := Argument.GetRequestJson();
        foreach KeyName in Request.Keys() do
            if not 'lines|expectedCount|repeatAfterEntryNo'.Split('|').Contains(KeyName) then
                exit(Fail(Argument, "Bifrost Error Code ori"::UnknownParameter, StrSubstNo(UnknownLbl, KeyName), KeyName, FormatNextLbl));
        if not Request.Get('lines', Token) then
            exit(Missing(Argument, 'lines'));
        if not Token.IsArray() then
            exit(Invalid(Argument, 'lines'));
        Lines := Token.AsArray();
        if Lines.Count() = 0 then
            exit(Invalid(Argument, 'lines'));
        for Index := 0 to Lines.Count() - 1 do begin
            Reader.SetLineIndex(Index);
            Lines.Get(Index, Token);
            if not Token.IsObject() then
                exit(Invalid(Argument, 'line'));
            TempBuffer.Init();
            TempBuffer."Line No." := (Index + 1) * 10000;
            if not ReadLine(Token.AsObject(), Argument, TempBuffer) then
                exit(false);
            TempBuffer.Insert();
        end;
        Index := -1;
        exit(ReadRepeatAfterEntryNo(Request, Argument));
    end;

    /// <summary>Returns the capacity entry number up to which matching entries are accepted as earlier postings.</summary>
    internal procedure GetRepeatAfterEntryNo(): Integer
    begin
        exit(RepeatAfterEntryNo);
    end;

    /// <summary>Refuses a request whose line is already posted and names the entry that allows an intentional repeat.</summary>
    internal procedure RefuseRepeat(var Argument: Record "Message Argument ori"; LineIndex: Integer; MatchingEntryNo: Integer)
    var
        RepeatLbl: Label 'Line %1 repeats capacity time that is already posted. The highest matching capacity ledger entry number for this request is %2. Nothing was posted.', Comment = '%1 = line index, %2 = entry number, is-IS=Lína %1 endurtekur afkastatíma sem er þegar bókaður. Hæsta samsvarandi færslunúmer afkasta fyrir þessa beiðni er %2. Ekkert var bókað.';
        RepeatNextLbl: Label 'Read entry %1 in table Capacity Ledger Entry with Data.Records.Get. Send the same request with repeatAfterEntryNo %1 only when the time must be posted again.', Comment = '%1 = entry number, is-IS=Lestu færslu %1 í töflunni Capacity Ledger Entry með Data.Records.Get. Sendu sömu beiðni með repeatAfterEntryNo %1 aðeins þegar bóka þarf tímann aftur.';
        EntryText: Text;
    begin
        EntryText := Format(MatchingEntryNo, 0, 9);
        Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(RepeatLbl, LineIndex, EntryText), 'lines[' + Format(LineIndex, 0, 9) + ']', '', '', StrSubstNo(RepeatNextLbl, EntryText));
    end;

    local procedure ReadRepeatAfterEntryNo(Request: JsonObject; var Argument: Record "Message Argument ori"): Boolean
    var
        Entry: Record "Capacity Ledger Entry";
        Token: JsonToken;
        Raw: Text;
        ParameterTok: Label 'repeatAfterEntryNo', Locked = true;
    begin
        RepeatAfterEntryNo := 0;
        if not Request.Get(ParameterTok, Token) then
            exit(true);
        Token.WriteTo(Raw);
        if not Token.IsValue() or not Evaluate(RepeatAfterEntryNo, Raw, 9) or (RepeatAfterEntryNo < 0) or (Raw <> Format(RepeatAfterEntryNo, 0, 9)) then
            exit(Invalid(Argument, ParameterTok));
        if RepeatAfterEntryNo = 0 then
            exit(true);
        // A number above the last entry would also accept entries that a later retry must find.
        Entry.SetFilter("Entry No.", '>=%1', RepeatAfterEntryNo);
        if Entry.IsEmpty() then
            exit(Invalid(Argument, ParameterTok));
        exit(true);
    end;

    local procedure ReadLine(Line: JsonObject; var Argument: Record "Message Argument ori"; var TempBuffer: Record "Item Journal Line" temporary): Boolean
    var
        Center: Record "Work Center";
        StopCode: Record Stop;
        KeyName: Text;
        Value: Text;
        MachineNo: Code[20];
    begin
        foreach KeyName in Line.Keys() do
            if not 'type|no|systemId|postingDate|documentNo|prodOrderNo|operationNo|routingReferenceNo|setupTime|runTime|stopTime|scrapQuantity|stopCode'.Split('|').Contains(KeyName) then
                exit(Fail(Argument, "Bifrost Error Code ori"::UnknownParameter, StrSubstNo(UnknownLbl, KeyName), KeyName, FormatNextLbl));
        if not Reader.ReadCenter(Line, Argument, Center, MachineNo) then
            exit(false);
        TempBuffer.Type := TempBuffer.Type::"Work Center";
        TempBuffer."No." := Center."No.";
        if MachineNo <> '' then begin
            TempBuffer.Type := TempBuffer.Type::"Machine Center";
            TempBuffer."No." := MachineNo;
        end;
        TempBuffer."Work Center No." := Center."No.";
        TempBuffer."Cap. Unit of Measure Code" := Center."Unit of Measure Code";
        if not Reader.ReadDate(Line, 'postingDate', Argument, TempBuffer."Posting Date") then
            exit(false);
        if not Reader.ReadText(Line, 'documentNo', 20, false, Argument, Value) then
            exit(false);
        TempBuffer."Document No." := CopyStr(Value, 1, 20);
        if not Reader.ReadText(Line, 'prodOrderNo', 20, false, Argument, Value) then
            exit(false);
        TempBuffer."Order No." := CopyStr(Value, 1, 20);
        if not Reader.ReadText(Line, 'operationNo', 10, false, Argument, Value) then
            exit(false);
        TempBuffer."Operation No." := CopyStr(Value, 1, 10);
        if not Reader.ReadText(Line, 'stopCode', 10, false, Argument, Value) then
            exit(false);
        TempBuffer."Stop Code" := CopyStr(Value, 1, 10);
        if (Value <> '') and not StopCode.Get(Value) then
            exit(Fail(Argument, "Bifrost Error Code ori"::RecordNotFound, NotFoundLbl, 'stopCode', FormatNextLbl));
        if not ReadDecimal(Line, 'setupTime', Argument, TempBuffer."Setup Time") then
            exit(false);
        if not ReadDecimal(Line, 'runTime', Argument, TempBuffer."Run Time") then
            exit(false);
        if not ReadDecimal(Line, 'stopTime', Argument, TempBuffer."Stop Time") then
            exit(false);
        if not ReadDecimal(Line, 'scrapQuantity', Argument, TempBuffer."Scrap Quantity") then
            exit(false);
        if (TempBuffer."Setup Time" + TempBuffer."Run Time" + TempBuffer."Stop Time" + TempBuffer."Scrap Quantity") = 0 then
            exit(Invalid(Argument, 'setupTime/runTime/stopTime/scrapQuantity'));
        if (TempBuffer."Order No." = '') <> (TempBuffer."Operation No." = '') then
            exit(Missing(Argument, 'prodOrderNo/operationNo'));
        if TempBuffer."Order No." = '' then
            exit(Fail(Argument, "Bifrost Error Code ori"::PreconditionFailed, LinkedLbl, 'prodOrderNo/operationNo', LinkedNextLbl));
        if (TempBuffer."Stop Time" > 0) and (TempBuffer."Stop Code" = '') then
            exit(Missing(Argument, 'stopCode'));
        exit(ResolveOperation(Line, Argument, TempBuffer));
    end;

    local procedure ResolveOperation(Line: JsonObject; var Argument: Record "Message Argument ori"; var TempBuffer: Record "Item Journal Line" temporary): Boolean
    var
        Order: Record "Production Order";
        Routing: Record "Prod. Order Routing Line";
        OrderLine: Record "Prod. Order Line";
        Token: JsonToken;
        Raw: Text;
        ReferenceNo: Integer;
    begin
        if not Order.Get(Order.Status::Released, TempBuffer."Order No.") then begin
            Order.SetRange("No.", TempBuffer."Order No.");
            if Order.IsEmpty() then
                exit(Fail(Argument, "Bifrost Error Code ori"::RecordNotFound, NotFoundLbl, 'prodOrderNo', LinkedNextLbl));
            exit(Fail(Argument, "Bifrost Error Code ori"::PreconditionFailed, ReleasedLbl, 'prodOrderNo', LinkedNextLbl));
        end;
        Routing.SetRange(Status, Routing.Status::Released);
        Routing.SetRange("Prod. Order No.", TempBuffer."Order No.");
        Routing.SetRange("Operation No.", TempBuffer."Operation No.");
        if Routing.IsEmpty() then
            exit(Fail(Argument, "Bifrost Error Code ori"::RecordNotFound, NotFoundLbl, 'operationNo', LinkedNextLbl));
        if Line.Get('routingReferenceNo', Token) then begin
            Token.WriteTo(Raw);
            if not Token.IsValue() or not Evaluate(ReferenceNo, Raw, 9) or (ReferenceNo < 0) or (Raw <> Format(ReferenceNo, 0, 9)) then
                exit(Invalid(Argument, 'routingReferenceNo'));
            Routing.SetRange("Routing Reference No.", ReferenceNo);
            if Routing.IsEmpty() then
                exit(Fail(Argument, "Bifrost Error Code ori"::RecordNotFound, NotFoundLbl, 'routingReferenceNo', ReferenceNextLbl));
        end;
        Routing.SetRange(Type, TempBuffer.Type);
        Routing.SetRange("No.", TempBuffer."No.");
        if Routing.IsEmpty() then
            exit(Fail(Argument, "Bifrost Error Code ori"::PreconditionFailed, ReleasedLbl, 'operationNo', LinkedNextLbl));
        if Routing.Count() <> 1 then
            exit(Fail(Argument, "Bifrost Error Code ori"::ConflictingIdentifiers, AmbiguousLbl, 'routingReferenceNo', ReferenceNextLbl));
        Routing.FindFirst();
        OrderLine.SetRange(Status, OrderLine.Status::Released);
        OrderLine.SetRange("Prod. Order No.", TempBuffer."Order No.");
        OrderLine.SetRange("Routing Reference No.", Routing."Routing Reference No.");
        OrderLine.SetRange("Routing No.", Routing."Routing No.");
        if OrderLine.Count() <> 1 then
            exit(Fail(Argument, "Bifrost Error Code ori"::ConflictingIdentifiers, AmbiguousLbl, 'routingReferenceNo', ReferenceNextLbl));
        OrderLine.FindFirst();
        TempBuffer."Order Type" := TempBuffer."Order Type"::Production;
        TempBuffer."Order Line No." := OrderLine."Line No.";
        TempBuffer."Item No." := OrderLine."Item No.";
        TempBuffer."Routing No." := Routing."Routing No.";
        TempBuffer."Routing Reference No." := Routing."Routing Reference No.";
        exit(true);
    end;

    local procedure ReadDecimal(Line: JsonObject; Name: Text; var Argument: Record "Message Argument ori"; var Value: Decimal): Boolean
    var
        Token: JsonToken;
        Raw: Text;
    begin
        Value := 0;
        if not Line.Get(Name, Token) then
            exit(true);
        Token.WriteTo(Raw);
        if not Token.IsValue() or not Evaluate(Value, Raw, 9) or (Value < 0) then
            exit(Invalid(Argument, Name));
        exit(true);
    end;

    /// <summary>Requires the exact line count even when the general confirmation policy is disabled.</summary>
    internal procedure Confirm(var Argument: Record "Message Argument ori"; Count: Integer): Boolean
    var
        Request: JsonObject;
        Token: JsonToken;
        Raw: Text;
        Expected: Integer;
    begin
        Index := -1;
        Request := Argument.GetRequestJson();
        if not Request.Get('expectedCount', Token) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::ConfirmationRequired, StrSubstNo(CountLbl, Count), 'expectedCount', Format(Count, 0, 9), '', StrSubstNo(CountNextLbl, Count));
            exit(false);
        end;
        Token.WriteTo(Raw);
        if not Token.IsValue() or not Evaluate(Expected, Raw, 9) or (Expected < 0) or (Raw <> Format(Expected, 0, 9)) then
            exit(Invalid(Argument, 'expectedCount'));
        if Expected <> Count then
            exit(Fail(Argument, "Bifrost Error Code ori"::ConfirmationMismatch, StrSubstNo(CountLbl, Count), 'expectedCount', StrSubstNo(CountNextLbl, Count)));
        exit(true);
    end;

    local procedure Missing(var Argument: Record "Message Argument ori"; Parameter: Text): Boolean
    begin
        exit(Fail(Argument, "Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingLbl, Parameter), Parameter, FormatNextLbl));
    end;

    local procedure Invalid(var Argument: Record "Message Argument ori"; Parameter: Text): Boolean
    begin
        exit(Fail(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(InvalidLbl, Parameter), Parameter, FormatNextLbl));
    end;

    local procedure Fail(var Argument: Record "Message Argument ori"; Code: Enum "Bifrost Error Code ori"; MessageText: Text; Parameter: Text; NextStep: Text): Boolean
    begin
        if Index >= 0 then begin
            MessageText := StrSubstNo(LineLbl, Index, MessageText);
            Parameter := 'lines[' + Format(Index, 0, 9) + '].' + Parameter;
        end;
        Argument.RespondWithError(Code, MessageText, Parameter, '', '', NextStep);
        exit(false);
    end;
}
