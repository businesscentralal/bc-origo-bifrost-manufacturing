namespace Origo.Bifrost.Manufacturing;

using Microsoft.Manufacturing.Document;
using Origo.Bifrost;
using System.Globalization;

/// <summary>Reads and validates a Manufacturing.ProductionOrder.Print request and finds the production order.</summary>
codeunit 10077457 "Prod Order Print Request ori"
{
    Access = Internal;
    Permissions = tabledata "Production Order" = R;

    var
        Reader: Codeunit "Mfg Prod Order Request ori";
        OrderNoValue: Text;
        OrderId: Guid;
        HasStatus: Boolean;
        OrderStatus: Enum "Production Order Status";
        DocumentName: Text;
        LanguageId: Integer;
        Staged: Boolean;
        StatusValuesTok: Label 'Simulated, Planned, FirmPlanned, Released, Finished', Locked = true;
        DocumentValuesTok: Label 'jobCard, materialRequisition, shortageList, pickingList', Locked = true;
        OutputValuesTok: Label 'inline, staged', Locked = true;

    /// <summary>Reads every parameter and collects all parameter problems before it answers.</summary>
    /// <param name="Argument">The message; receives the refusal.</param>
    /// <returns>True when the request is valid.</returns>
    internal procedure Read(var Argument: Record "Message Argument ori"): Boolean
    var
        Request: JsonObject;
        IdText: Text;
        IdentityLbl: Label 'Send no or systemId to identify the production order.', Comment = 'is-IS=Sendu no eða systemId til að auðkenna framleiðslupöntunina.';
        IdentityNextLbl: Label 'Read production orders with Data.Records.Get and send no or systemId.', Comment = 'is-IS=Lestu framleiðslupantanir með Data.Records.Get og sendu no eða systemId.';
    begin
        Request := Argument.GetRequestJson();
        Reader.CheckKeys('no|systemId|status|document|languageCode|output', Request, Argument);
        OrderNoValue := OptionalText(Request, 'no', 20, Argument);
        IdText := OptionalText(Request, 'systemId', 50, Argument);
        if IdText <> '' then
            if not Evaluate(OrderId, IdText) or IsNullGuid(OrderId) then
                Reader.BadFormat('systemId', Argument);
        if IsAbsent(Request, 'no') and IsAbsent(Request, 'systemId') then
            Argument.AddError("Bifrost Error Code ori"::MissingParameter, IdentityLbl, 'no/systemId', '', '', IdentityNextLbl);
        ReadStatus(Request, Argument);
        ReadDocument(Request, Argument);
        ReadLanguage(Request, Argument);
        ReadOutput(Request, Argument);
        exit(not Reader.RespondIfErrors(Argument));
    end;

    /// <summary>Finds the one production order the request names, or answers why there is none.</summary>
    /// <param name="Argument">The message; receives the refusal.</param>
    /// <param name="ProductionOrder">Receives the production order.</param>
    /// <returns>True when exactly one order matches every identifier.</returns>
    internal procedure FindOrder(var Argument: Record "Message Argument ori"; var ProductionOrder: Record "Production Order"): Boolean
    var
        Statuses: Text;
        NotFoundLbl: Label 'The production order was not found.', Comment = 'is-IS=Framleiðslupöntunin fannst ekki.';
        NotFoundNextLbl: Label 'Read production orders with Data.Records.Get and check no, systemId and status.', Comment = 'is-IS=Lestu framleiðslupantanir með Data.Records.Get og athugaðu no, systemId og status.';
        ConflictLbl: Label 'The identifiers do not name the same production order.', Comment = 'is-IS=Auðkennin vísa ekki á sömu framleiðslupöntun.';
        ConflictNextLbl: Label 'Send no, systemId and status that belong to the same production order, or send only systemId.', Comment = 'is-IS=Sendu no, systemId og status sem tilheyra sömu framleiðslupöntun, eða sendu aðeins systemId.';
        AmbiguousLbl: Label 'Production order number %1 exists with more than one status: %2.', Comment = '%1 = order number, %2 = list of statuses, is-IS=Framleiðslupöntunarnúmerið %1 er til með fleiri en einni stöðu: %2.';
        AmbiguousNextLbl: Label 'Send status with one of these values, or send systemId.', Comment = 'is-IS=Sendu status með einu af þessum gildum, eða sendu systemId.';
    begin
        ProductionOrder.ReadIsolation := IsolationLevel::ReadCommitted;
        ProductionOrder.SetLoadFields(Status, "No.");
        if not IsNullGuid(OrderId) then begin
            if not ProductionOrder.GetBySystemId(OrderId) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::RecordNotFound, NotFoundLbl, 'systemId', Format(OrderId, 0, 4), '', NotFoundNextLbl);
                exit(false);
            end;
            if ((OrderNoValue <> '') and (ProductionOrder."No." <> OrderNo())) or (HasStatus and (ProductionOrder.Status <> OrderStatus)) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::ConflictingIdentifiers, ConflictLbl, 'no/systemId/status', '', '', ConflictNextLbl);
                exit(false);
            end;
            exit(true);
        end;
        ProductionOrder.SetRange("No.", OrderNo());
        if HasStatus then
            ProductionOrder.SetRange(Status, OrderStatus);
        if not ProductionOrder.FindSet() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::RecordNotFound, NotFoundLbl, 'no', OrderNoValue, '', NotFoundNextLbl);
            exit(false);
        end;
        Statuses := StatusNames(ProductionOrder);
        if Statuses.Contains(',') then begin
            Argument.RespondWithError("Bifrost Error Code ori"::AmbiguousRecord, StrSubstNo(AmbiguousLbl, OrderNo(), Statuses), 'status', '', Statuses, AmbiguousNextLbl);
            exit(false);
        end;
        ProductionOrder.FindFirst();
        exit(true);
    end;

    /// <summary>Returns the document name as this type writes it, whatever case the caller used.</summary>
    /// <returns>jobCard, materialRequisition, shortageList or pickingList.</returns>
    internal procedure GetDocument(): Text
    begin
        exit(DocumentName);
    end;

    /// <summary>Returns the language the document is printed in.</summary>
    /// <returns>A Windows language ID, or 0 for the language of the call.</returns>
    internal procedure GetLanguageId(): Integer
    begin
        exit(LanguageId);
    end;

    /// <summary>Returns whether the PDF is stored as a staged file.</summary>
    /// <returns>True for output staged.</returns>
    internal procedure IsStaged(): Boolean
    begin
        exit(Staged);
    end;

    local procedure OrderNo(): Code[20]
    begin
        exit(CopyStr(OrderNoValue, 1, 20));
    end;

    local procedure StatusNames(var ProductionOrder: Record "Production Order"): Text
    var
        Lookup: Codeunit "Mfg Prod Order Lookup ori";
        Names: TextBuilder;
    begin
        repeat
            if Names.Length() > 0 then
                Names.Append(', ');
            Names.Append(Lookup.StatusName(ProductionOrder.Status));
        until ProductionOrder.Next() = 0;
        exit(Names.ToText());
    end;

    /// <summary>A key that is missing, null or blank counts as not sent.</summary>
    local procedure IsAbsent(Request: JsonObject; KeyName: Text): Boolean
    var
        Token: JsonToken;
        Raw: Text;
    begin
        if not Request.Get(KeyName, Token) then
            exit(true);
        if not Token.IsValue() then
            exit(false);
        if Token.AsValue().IsNull() then
            exit(true);
        Token.WriteTo(Raw);
        if CopyStr(Raw, 1, 1) <> '"' then
            exit(false);
        exit(Token.AsValue().AsText().Trim() = '');
    end;

    local procedure OptionalText(Request: JsonObject; KeyName: Text; Maximum: Integer; var Argument: Record "Message Argument ori"): Text
    begin
        if IsAbsent(Request, KeyName) then
            exit('');
        exit(Reader.ReadText(Request, KeyName, false, Maximum, Argument));
    end;

    local procedure ReadStatus(Request: JsonObject; var Argument: Record "Message Argument ori")
    var
        Value: Text;
    begin
        Value := OptionalText(Request, 'status', MaxTextLength(), Argument);
        if Value = '' then
            exit;
        HasStatus := true;
        case LowerCase(Value) of
            'simulated':
                OrderStatus := OrderStatus::Simulated;
            'planned':
                OrderStatus := OrderStatus::Planned;
            'firmplanned', 'firm planned':
                OrderStatus := OrderStatus::"Firm Planned";
            'released':
                OrderStatus := OrderStatus::Released;
            'finished':
                OrderStatus := OrderStatus::Finished;
            else
                Refuse('status', Value, StatusValuesTok, Argument);
        end;
    end;

    local procedure ReadDocument(Request: JsonObject; var Argument: Record "Message Argument ori")
    var
        Value: Text;
        MissingLbl: Label 'document is required.', Comment = 'is-IS=document er áskilið.';
    begin
        if IsAbsent(Request, 'document') then begin
            Argument.AddError("Bifrost Error Code ori"::MissingParameter, MissingLbl, 'document', '', DocumentValuesTok, ValuesNextStep('document', DocumentValuesTok));
            exit;
        end;
        Value := OptionalText(Request, 'document', MaxTextLength(), Argument);
        case LowerCase(Value) of
            '':
                exit;
            'jobcard':
                DocumentName := 'jobCard';
            'materialrequisition':
                DocumentName := 'materialRequisition';
            'shortagelist':
                DocumentName := 'shortageList';
            'pickinglist':
                DocumentName := 'pickingList';
            else
                Refuse('document', Value, DocumentValuesTok, Argument);
        end;
    end;

    local procedure ReadLanguage(Request: JsonObject; var Argument: Record "Message Argument ori")
    var
        Language: Codeunit Language;
        Value: Text;
        ExpectedLbl: Label 'A code from the Languages page', Comment = 'is-IS=Kóði af síðunni Tungumál';
        LanguageNextLbl: Label 'Send a code from the Languages page in Business Central, or leave languageCode out.', Comment = 'is-IS=Sendu kóða af síðunni Tungumál í Business Central, eða slepptu languageCode.';
    begin
        Value := OptionalText(Request, 'languageCode', MaxTextLength(), Argument);
        if Value = '' then
            exit;
        if StrLen(Value) <= 10 then
            LanguageId := Language.GetLanguageId(CopyStr(Value, 1, 10));
        if LanguageId = 0 then
            Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(ValueText(), 'languageCode', Shorten(Value)), 'languageCode', Shorten(Value), ExpectedLbl, LanguageNextLbl);
    end;

    local procedure ReadOutput(Request: JsonObject; var Argument: Record "Message Argument ori")
    var
        Value: Text;
    begin
        Value := OptionalText(Request, 'output', MaxTextLength(), Argument);
        case LowerCase(Value) of
            '', 'inline':
                exit;
            'staged':
                Staged := true;
            else
                Refuse('output', Value, OutputValuesTok, Argument);
        end;
    end;

    local procedure Refuse(KeyName: Text; Value: Text; AllowedValues: Text; var Argument: Record "Message Argument ori")
    begin
        Argument.AddError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(ValueText(), KeyName, Shorten(Value)), KeyName, Shorten(Value), AllowedValues, ValuesNextStep(KeyName, AllowedValues));
    end;

    local procedure ValueText(): Text
    var
        ValueLbl: Label '%1 does not accept the value %2.', Comment = '%1 = parameter, %2 = value, is-IS=%1 tekur ekki við gildinu %2.';
    begin
        exit(ValueLbl);
    end;

    local procedure ValuesNextStep(KeyName: Text; AllowedValues: Text): Text
    var
        ValuesNextLbl: Label 'Send %1 with one of these values: %2.', Comment = '%1 = parameter, %2 = list of values, is-IS=Sendu %1 með einu af þessum gildum: %2.';
    begin
        exit(StrSubstNo(ValuesNextLbl, KeyName, AllowedValues));
    end;

    local procedure Shorten(Value: Text): Text
    begin
        exit(CopyStr(Value, 1, 80));
    end;

    /// <summary>A text outside the list is InvalidParameter with its values, whatever its length.</summary>
    local procedure MaxTextLength(): Integer
    begin
        exit(2147483647);
    end;
}
