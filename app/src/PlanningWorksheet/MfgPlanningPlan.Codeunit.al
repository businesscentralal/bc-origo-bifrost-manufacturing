namespace Origo.Bifrost.Manufacturing;

using Microsoft.Inventory.Requisition;
using Microsoft.Manufacturing.Document;
using Origo.Bifrost;

/// <summary>Validates and selects accepted production suggestions without writing worksheet or business data.</summary>
codeunit 10077119 "Mfg Planning Plan ori"
{
    Access = Internal;

    /// <summary>Builds a unique eligible selection and localized skips; Released targets refuse the entire request.</summary>
    internal procedure ReadPlan(var Argument: Record "Message Argument ori"; var TempEligible: Record "Requisition Line" temporary; var Skipped: JsonArray; var NewStatus: Enum "Planning Create Prod. Order"): Boolean
    var
        Batch: Record "Requisition Wksh. Name";
        Line: Record "Requisition Line";
        Reader: Codeunit "Mfg Prod Order Request ori";
        Request: JsonObject;
        Token: JsonToken;
        Entry: JsonToken;
        Values: JsonArray;
        LineNos: List of [Integer];
        TemplateName: Code[10];
        BatchName: Code[10];
        StatusText: Text;
        Raw: Text;
        LineNo: Integer;
        WorksheetLbl: Label 'The planning worksheet does not exist.', Comment = 'is-IS=Áætlunarvinnublaðið er ekki til.';
        WorksheetNextLbl: Label 'Read the planning worksheet template and batch names with Data.Records.Get.', Comment = 'is-IS=Lestu heiti sniðmáts og keyrslu áætlunarvinnublaðs með Data.Records.Get.';
        StatusLbl: Label 'prodOrderStatus must be Planned or FirmPlanned.', Comment = 'is-IS=prodOrderStatus verður að vera Planned eða FirmPlanned.';
        StatusNextLbl: Label 'Send Planned or FirmPlanned, or omit prodOrderStatus to create Firm Planned orders. Existing order status stays unchanged.', Comment = 'is-IS=Sendu Planned eða FirmPlanned, eða slepptu prodOrderStatus til að stofna fastáætlaðar pantanir. Staða fyrirliggjandi pöntunar helst óbreytt.';
        EmptyLbl: Label 'lineNos must contain at least one line number.', Comment = 'is-IS=lineNos verður að innihalda að minnsta kosti eitt línunúmer.';
        LinesNextLbl: Label 'Send positive integer worksheet line numbers, or omit lineNos to select accepted production suggestions.', Comment = 'is-IS=Sendu jákvæð heiltölulínunúmer vinnublaðs, eða slepptu lineNos til að velja samþykktar framleiðslutillögur.';
        NotFoundLbl: Label 'Worksheet line %1 does not exist.', Comment = '%1 = worksheet line number, is-IS=Vinnublaðslína %1 er ekki til.';
    begin
        TempEligible.Reset();
        TempEligible.DeleteAll();
        Clear(Skipped);
        Request := Argument.GetRequestJson();
        Reader.CheckKeys('worksheetTemplateName|journalBatchName|lineNos|prodOrderStatus|expectedCount', Request, Argument);
        TemplateName := CopyStr(Reader.ReadText(Request, 'worksheetTemplateName', true, 10, Argument), 1, 10);
        BatchName := CopyStr(Reader.ReadText(Request, 'journalBatchName', true, 10, Argument), 1, 10);
        NewStatus := NewStatus::"Firm Planned";
        if Request.Contains('prodOrderStatus') then begin
            StatusText := Reader.ReadText(Request, 'prodOrderStatus', true, 11, Argument);
            case LowerCase(StatusText) of
                'planned':
                    NewStatus := NewStatus::Planned;
                'firmplanned':
                    ;
                else
                    if not Argument.HasCollectedErrors() then
                        Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StatusLbl, 'prodOrderStatus', StatusText, 'Planned|FirmPlanned', StatusNextLbl);
            end;
        end;
        if Request.Contains('expectedCount') then
            Reader.ReadInteger(Request, 'expectedCount', true, Argument);
        if Request.Get('lineNos', Token) then
            if not Token.IsArray() then
                Reader.BadFormat('lineNos', Argument)
            else begin
                Values := Token.AsArray();
                if Values.Count() = 0 then
                    Argument.AddError("Bifrost Error Code ori"::InvalidParameter, EmptyLbl, 'lineNos', '', '', LinesNextLbl);
                foreach Entry in Values do begin
                    Entry.WriteTo(Raw);
                    if not Entry.IsValue() or not Evaluate(LineNo, Raw, 9) then
                        Reader.BadFormat('lineNos', Argument)
                    else
                        if LineNo <= 0 then
                            Reader.BadFormat('lineNos', Argument)
                        else
                            if not LineNos.Contains(LineNo) then
                                LineNos.Add(LineNo);
                end;
            end;
        if Reader.RespondIfErrors(Argument) then
            exit(false);
        Batch.SetLoadFields("Worksheet Template Name", Name);
        if not Batch.Get(TemplateName, BatchName) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::RecordNotFound, WorksheetLbl, 'journalBatchName', BatchName, '', WorksheetNextLbl);
            exit(false);
        end;
        if Request.Contains('lineNos') then
            foreach LineNo in LineNos do
                if not Line.Get(TemplateName, BatchName, LineNo) then
                    Argument.AddError("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(NotFoundLbl, LineNo), 'lineNos', Format(LineNo, 0, 9), '', LinesNextLbl)
                else
                    Classify(Line, TempEligible, Skipped, Argument)
        else begin
            Line.SetRange("Worksheet Template Name", TemplateName);
            Line.SetRange("Journal Batch Name", BatchName);
            Line.SetRange("Accept Action Message", true);
            Line.SetRange("Replenishment System", Line."Replenishment System"::"Prod. Order");
            if Line.FindSet() then
                repeat
                    Classify(Line, TempEligible, Skipped, Argument);
                until Line.Next() = 0;
        end;
        if Reader.RespondIfErrors(Argument) then
            exit(false);
        if TempEligible.IsEmpty() then begin
            RespondNoneEligible(Skipped, Argument);
            exit(false);
        end;
        exit(true);
    end;

    /// <summary>Refuses a selection without eligible lines and lists the skipped lines as the successful answer does.</summary>
    local procedure RespondNoneEligible(Skipped: JsonArray; var Argument: Record "Message Argument ori")
    var
        Response: JsonObject;
        NoneLbl: Label 'No eligible production suggestions were selected. Nothing was changed.', Comment = 'is-IS=Engar gildar framleiðslutillögur voru valdar. Engu var breytt.';
        NoneNextLbl: Label 'Review skipped entries, accept supported production suggestions and retry.', Comment = 'is-IS=Farðu yfir slepptar færslur, samþykktu studdar framleiðslutillögur og reyndu aftur.';
    begin
        Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, NoneLbl, '', '', '', NoneNextLbl);
        Response := Argument.GetResponseJson();
        Response.Add('skipped', Skipped);
        Argument.SetResponseJson(Response);
    end;

    local procedure Classify(Line: Record "Requisition Line"; var TempEligible: Record "Requisition Line" temporary; var Skipped: JsonArray; var Argument: Record "Message Argument ori")
    var
        Order: Record "Production Order";
        OrderLine: Record "Prod. Order Line";
        NotAcceptedLbl: Label 'The suggestion is not accepted.', Comment = 'is-IS=Tillagan er ekki samþykkt.';
        AcceptNextLbl: Label 'Accept the suggestion in the planning worksheet before carrying it out.', Comment = 'is-IS=Samþykktu tillöguna á áætlunarvinnublaði áður en henni er framfylgt.';
        OtherLbl: Label 'The suggestion does not replenish a production order.', Comment = 'is-IS=Tillagan endurnýjar ekki framleiðslupöntun.';
        OtherNextLbl: Label 'Use Inventory.PlanningWorksheet.CarryOut for purchase, transfer and assembly suggestions.', Comment = 'is-IS=Notaðu Inventory.PlanningWorksheet.CarryOut fyrir innkaupa-, flutnings- og samsetningartillögur.';
        CancelLbl: Label 'Cancel and unsupported suggestions are excluded because production orders and lines must be kept.', Comment = 'is-IS=Afturköllun og óstuddar tillögur eru undanskildar því varðveita verður framleiðslupantanir og línur.';
        ManualNextLbl: Label 'Review and handle this suggestion manually in Business Central.', Comment = 'is-IS=Farðu yfir og afgreiddu þessa tillögu handvirkt í Business Central.';
        ReleasedLbl: Label 'A selected suggestion targets an order outside Planned and Firm Planned. Nothing was changed.', Comment = 'is-IS=Valin tillaga vísar í pöntun sem er hvorki áætluð né fastáætluð. Engu var breytt.';
        ReleasedNextLbl: Label 'Use Manufacturing.ProductionOrder.Reschedule for supported date changes; otherwise handle the order manually in Business Central.', Comment = 'is-IS=Notaðu Manufacturing.ProductionOrder.Reschedule fyrir studdar dagsetningarbreytingar; annars skaltu afgreiða pöntunina handvirkt í Business Central.';
        MissingLbl: Label 'The referenced production order or line no longer exists.', Comment = 'is-IS=Framleiðslupöntunin eða línan sem vísað er í er ekki lengur til.';
    begin
        if not Line."Accept Action Message" then begin
            AddSkip(Line, 'notAccepted', NotAcceptedLbl, AcceptNextLbl, Skipped);
            exit;
        end;
        if Line."Replenishment System" <> Line."Replenishment System"::"Prod. Order" then begin
            AddSkip(Line, 'notProduction', OtherLbl, OtherNextLbl, Skipped);
            exit;
        end;
        if (Line."Action Message" <> Line."Action Message"::New) and
           (Line."Ref. Order Status" in [Line."Ref. Order Status"::Simulated, Line."Ref. Order Status"::Released, Line."Ref. Order Status"::Finished]) then begin
            Argument.AddError("Bifrost Error Code ori"::PreconditionFailed, ReleasedLbl, 'lineNos', Format(Line."Line No.", 0, 9), '', ReleasedNextLbl);
            exit;
        end;
        if not (Line."Action Message" in [Line."Action Message"::New, Line."Action Message"::"Change Qty.", Line."Action Message"::Reschedule, Line."Action Message"::"Resched. & Chg. Qty."]) then begin
            AddSkip(Line, 'unsupportedAction', CancelLbl, ManualNextLbl, Skipped);
            exit;
        end;
        if Line."Action Message" <> Line."Action Message"::New then
            if (Line."Ref. Order Type" <> Line."Ref. Order Type"::"Prod. Order") or
               not Order.Get(Line."Ref. Order Status", Line."Ref. Order No.") or
               not OrderLine.Get(Line."Ref. Order Status", Line."Ref. Order No.", Line."Ref. Line No.") then begin
                Argument.AddError("Bifrost Error Code ori"::RecordNotFound, MissingLbl, 'lineNos', Format(Line."Line No.", 0, 9), '', ManualNextLbl);
                exit;
            end;
        TempEligible := Line;
        TempEligible.Insert();
    end;

    local procedure AddSkip(Line: Record "Requisition Line"; ReasonCode: Text; Reason: Text; NextStep: Text; var Skipped: JsonArray)
    var
        Entry: JsonObject;
    begin
        Entry.Add('lineNo', Line."Line No.");
        Entry.Add('reasonCode', ReasonCode);
        Entry.Add('reason', Reason);
        Entry.Add('nextStep', NextStep);
        Skipped.Add(Entry);
    end;
}
