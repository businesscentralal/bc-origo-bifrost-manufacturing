namespace Origo.Bifrost.Manufacturing;

using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;

/// <summary>Validates capacity identities and date ranges without changing business data.</summary>
codeunit 10077124 "Mfg Capacity Request ori"
{
    Access = Internal;

    var
        LinePrefix: Text;
        LineLbl: Label 'Line %1: %2', Comment = '%1 = line index, %2 = refusal, is-IS=Lína %1: %2';
        InvalidLbl: Label 'Invalid value for %1.', Comment = '%1 = parameter, is-IS=Ógilt gildi fyrir %1.';
        MissingLbl: Label '%1 is required.', Comment = '%1 = parameter, is-IS=%1 er áskilið.';
        UnknownLbl: Label 'Unknown parameter %1.', Comment = '%1 = parameter, is-IS=Óþekkt færibreyta %1.';
        FormatNextLbl: Label 'Use the parameters and formats documented by describe_message_type.', Comment = 'is-IS=Notaðu færibreytur og snið sem describe_message_type lýsir.';
        NotFoundLbl: Label 'The selected work or machine center was not found.', Comment = 'is-IS=Valin vinnu- eða vélastöð fannst ekki.';
        LookupNextLbl: Label 'Read the centers with Data.Records.Get and send matching identifiers.', Comment = 'is-IS=Lestu stöðvarnar með Data.Records.Get og sendu samsvarandi auðkenni.';
        ConflictLbl: Label 'The identifiers refer to different centers.', Comment = 'is-IS=Auðkennin vísa á mismunandi stöðvar.';
        BlockedLbl: Label 'The selected center or its work center is blocked.', Comment = 'is-IS=Valin stöð eða vinnustöð hennar er læst.';
        BlockedNextLbl: Label 'Ask an administrator to review the blocked center before retrying.', Comment = 'is-IS=Biddu kerfisstjóra um að yfirfara læstu stöðina áður en þú reynir aftur.';
        NoCalendarLbl: Label 'The work center has no shop calendar.', Comment = 'is-IS=Vinnustöðin er ekki með vinnudagatal.';
        NoCalendarNextLbl: Label 'Set a shop calendar on the work center with Data.Records.Set, then calculate again.', Comment = 'is-IS=Settu vinnudagatal á vinnustöðina með Data.Records.Set og reiknaðu aftur.';
        FilterNotFoundLbl: Label 'No work or machine center matches noFilter.', Comment = 'is-IS=Engin vinnu- eða vélastöð passar við noFilter.';
        FilteredParentLbl: Label 'The work center of center %1 was not found. Nothing was calculated.', Comment = '%1 = center number, is-IS=Vinnustöð stöðvarinnar %1 fannst ekki. Ekkert var reiknað.';
        FilteredBlockedLbl: Label 'Center %1 or its work center is blocked. Nothing was calculated.', Comment = '%1 = center number, is-IS=Stöð %1 eða vinnustöð hennar er læst. Ekkert var reiknað.';
        FilteredBlockedNextLbl: Label 'Narrow noFilter to leave the blocked center out, or ask an administrator to review it.', Comment = 'is-IS=Þrengdu noFilter til að sleppa læstu stöðinni eða biddu kerfisstjóra um að yfirfara hana.';
        FilteredCalendarLbl: Label 'Work center %1 has no shop calendar. Nothing was calculated.', Comment = '%1 = work center number, is-IS=Vinnustöð %1 er ekki með vinnudagatal. Ekkert var reiknað.';
        PermissionLbl: Label 'The Manufacturing read role is required.', Comment = 'is-IS=Leshlutverk framleiðslu er áskilið.';
        PermissionNextLbl: Label 'Ask an administrator to assign the Bifrost Read or Full role with Manufacturing access.', Comment = 'is-IS=Biddu kerfisstjóra um að úthluta Bifrost Read eða Full hlutverki með aðgangi að framleiðslu.';

    /// <summary>Validates strict parameters and resolves the center before calculating any period.</summary>
    internal procedure ReadLoad(var Argument: Record "Message Argument ori"; var Center: Record "Work Center"; var MachineNo: Code[20]; var StartingDate: Date; var EndingDate: Date; var PeriodType: Text): Boolean
    var
        Gate: Record "Mfg Write Gate ori";
        Request: JsonObject;
        Allowed: List of [Text];
        KeyName: Text;
    begin
        if not Gate.ReadPermission() then
            exit(Refuse(Argument, "Bifrost Error Code ori"::PermissionDenied, PermissionLbl, '', PermissionNextLbl));
        Request := Argument.GetRequestJson();
        Allowed := 'type|no|systemId|startingDate|endingDate|periodType'.Split('|');
        foreach KeyName in Request.Keys() do
            if not Allowed.Contains(KeyName) then
                exit(Refuse(Argument, "Bifrost Error Code ori"::UnknownParameter, StrSubstNo(UnknownLbl, KeyName), KeyName, FormatNextLbl));
        if not ReadDate(Request, 'startingDate', Argument, StartingDate) then
            exit(false);
        if not ReadDate(Request, 'endingDate', Argument, EndingDate) then
            exit(false);
        if EndingDate < StartingDate then
            exit(Invalid(Argument, 'endingDate'));
        if not ReadText(Request, 'periodType', 5, true, Argument, PeriodType) then
            exit(false);
        if not (PeriodType in ['day', 'week', 'month']) then
            exit(Invalid(Argument, 'periodType'));
        exit(ReadCenter(Request, Argument, Center, MachineNo));
    end;

    /// <summary>Validates strict calendar calculation parameters and returns the selected centers as a filtered record view. Every selected center needs a shop calendar on its work center.</summary>
    internal procedure ReadCalculate(var Argument: Record "Message Argument ori"; var Center: Record "Work Center"; var Machine: Record "Machine Center"; var IsMachine: Boolean; var CenterFilter: Text; var StartingDate: Date; var EndingDate: Date): Boolean
    var
        Request: JsonObject;
        Allowed: List of [Text];
        KeyName: Text;
        MachineNo: Code[20];
    begin
        Request := Argument.GetRequestJson();
        Allowed := 'type|no|systemId|noFilter|startingDate|endingDate'.Split('|');
        foreach KeyName in Request.Keys() do
            if not Allowed.Contains(KeyName) then
                exit(Refuse(Argument, "Bifrost Error Code ori"::UnknownParameter, StrSubstNo(UnknownLbl, KeyName), KeyName, FormatNextLbl));
        if not ReadDate(Request, 'startingDate', Argument, StartingDate) then
            exit(false);
        if not ReadDate(Request, 'endingDate', Argument, EndingDate) then
            exit(false);
        if EndingDate < StartingDate then
            exit(Invalid(Argument, 'endingDate'));
        if not ReadText(Request, 'noFilter', 250, false, Argument, CenterFilter) then
            exit(false);
        if CenterFilter <> '' then
            exit(ReadCenterFilter(Request, Argument, Center, Machine, IsMachine, CenterFilter));
        if Request.Contains('type') and not (Request.Contains('no') or Request.Contains('systemId')) then
            exit(Refuse(Argument, "Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingLbl, 'no/systemId/noFilter'), 'no/systemId/noFilter', LookupNextLbl));
        if not ReadCenter(Request, Argument, Center, MachineNo) then
            exit(false);
        IsMachine := MachineNo <> '';
        if not HasShopCalendar(Center."No.") then
            exit(Refuse(Argument, "Bifrost Error Code ori"::PreconditionFailed, NoCalendarLbl, 'no/systemId', NoCalendarNextLbl));
        if IsMachine then begin
            Machine.Get(MachineNo);
            Machine.SetRecFilter();
        end else
            Center.SetRecFilter();
        exit(true);
    end;

    /// <summary>Resolves noFilter to a center view and refuses the whole request when any matching center cannot be calculated.</summary>
    local procedure ReadCenterFilter(Request: JsonObject; var Argument: Record "Message Argument ori"; var Center: Record "Work Center"; var Machine: Record "Machine Center"; var IsMachine: Boolean; CenterFilter: Text): Boolean
    var
        Kind: Text;
    begin
        if not ReadText(Request, 'type', 13, true, Argument, Kind) then
            exit(false);
        if not (Kind in ['workCenter', 'machineCenter']) then
            exit(Invalid(Argument, 'type'));
        if Request.Contains('no') or Request.Contains('systemId') then
            exit(Invalid(Argument, 'no/systemId/noFilter'));
        IsMachine := Kind = 'machineCenter';
        if not TrySetCenterFilter(Center, Machine, IsMachine, CenterFilter) then
            exit(Invalid(Argument, 'noFilter'));
        if IsMachine then begin
            Machine.ReadIsolation := IsolationLevel::ReadCommitted;
            Machine.SetLoadFields("No.", "Work Center No.", Blocked);
            if not Machine.FindSet() then
                exit(FilterNotFound(Argument));
            repeat
                if not CheckFilteredCenter(Argument, Machine."No.", Machine."Work Center No.", Machine.Blocked) then
                    exit(false);
            until Machine.Next() = 0;
        end else begin
            Center.ReadIsolation := IsolationLevel::ReadCommitted;
            Center.SetLoadFields("No.", Blocked);
            if not Center.FindSet() then
                exit(FilterNotFound(Argument));
            repeat
                if not CheckFilteredCenter(Argument, Center."No.", Center."No.", false) then
                    exit(false);
            until Center.Next() = 0;
        end;
        exit(true);
    end;

    local procedure CheckFilteredCenter(var Argument: Record "Message Argument ori"; CenterNo: Code[20]; WorkCenterNo: Code[20]; MachineBlocked: Boolean): Boolean
    var
        Center: Record "Work Center";
    begin
        Center.ReadIsolation := IsolationLevel::ReadCommitted;
        Center.SetLoadFields(Blocked, "Shop Calendar Code");
        if not Center.Get(WorkCenterNo) then
            exit(Refuse(Argument, "Bifrost Error Code ori"::RecordNotFound, StrSubstNo(FilteredParentLbl, CenterNo), 'noFilter', LookupNextLbl));
        if MachineBlocked or Center.Blocked then
            exit(Refuse(Argument, "Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(FilteredBlockedLbl, CenterNo), 'noFilter', FilteredBlockedNextLbl));
        if Center."Shop Calendar Code" = '' then
            exit(Refuse(Argument, "Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(FilteredCalendarLbl, WorkCenterNo), 'noFilter', NoCalendarNextLbl));
        exit(true);
    end;

    /// <summary>Applies the caller's filter expression; false when Business Central cannot parse it. Reads and writes nothing.</summary>
    [TryFunction]
    local procedure TrySetCenterFilter(var Center: Record "Work Center"; var Machine: Record "Machine Center"; IsMachine: Boolean; CenterFilter: Text)
    begin
        if IsMachine then
            Machine.SetFilter("No.", CenterFilter)
        else
            Center.SetFilter("No.", CenterFilter);
    end;

    local procedure HasShopCalendar(WorkCenterNo: Code[20]): Boolean
    var
        Center: Record "Work Center";
    begin
        Center.ReadIsolation := IsolationLevel::ReadCommitted;
        Center.SetLoadFields("Shop Calendar Code");
        Center.Get(WorkCenterNo);
        exit(Center."Shop Calendar Code" <> '');
    end;

    /// <summary>Resolves a work or machine center without writing records.</summary>
    internal procedure ReadCenter(Request: JsonObject; var Argument: Record "Message Argument ori"; var Center: Record "Work Center"; var MachineNo: Code[20]): Boolean
    var
        Machine: Record "Machine Center";
        Kind: Text;
        Number: Text;
        IdText: Text;
        Id: Guid;
    begin
        if not ReadText(Request, 'type', 13, true, Argument, Kind) then
            exit(false);
        if not (Kind in ['workCenter', 'machineCenter']) then
            exit(Invalid(Argument, 'type'));
        if not ReadText(Request, 'no', 20, false, Argument, Number) then
            exit(false);
        if not ReadText(Request, 'systemId', 38, false, Argument, IdText) then
            exit(false);
        if (Number = '') and (IdText = '') then
            exit(Refuse(Argument, "Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingLbl, 'no/systemId'), 'no/systemId', LookupNextLbl));
        if IdText <> '' then
            if not Evaluate(Id, IdText) or IsNullGuid(Id) then
                exit(Invalid(Argument, 'systemId'));
        Center.ReadIsolation := IsolationLevel::ReadCommitted;
        Center.SetLoadFields("No.", "Unit of Measure Code", Blocked);
        MachineNo := '';
        if Kind = 'workCenter' then begin
            if IdText <> '' then begin
                if not Center.GetBySystemId(Id) then
                    exit(NotFound(Argument));
                if Number <> '' then begin
                    if Center."No." <> UpperCase(Number) then
                        exit(Conflict(Argument));
                    exit(Invalid(Argument, 'no/systemId'));
                end;
            end else
                if not Center.Get(Number) then
                    exit(NotFound(Argument));
        end else begin
            Machine.ReadIsolation := IsolationLevel::ReadCommitted;
            Machine.SetLoadFields("No.", "Work Center No.", Blocked);
            if IdText <> '' then begin
                if not Machine.GetBySystemId(Id) then
                    exit(NotFound(Argument));
                if Number <> '' then begin
                    if Machine."No." <> UpperCase(Number) then
                        exit(Conflict(Argument));
                    exit(Invalid(Argument, 'no/systemId'));
                end;
            end else
                if not Machine.Get(Number) then
                    exit(NotFound(Argument));
            if Machine.Blocked then
                exit(Blocked(Argument));
            if not Center.Get(Machine."Work Center No.") then
                exit(NotFound(Argument));
            MachineNo := Machine."No.";
        end;
        if Center.Blocked then
            exit(Blocked(Argument));
        exit(true);
    end;

    /// <summary>Reads one strict JSON string.</summary>
    internal procedure ReadText(Request: JsonObject; Name: Text; Maximum: Integer; Required: Boolean; var Argument: Record "Message Argument ori"; var Value: Text): Boolean
    var
        Token: JsonToken;
        Raw: Text;
    begin
        Clear(Value);
        if Request.Get(Name, Token) then begin
            Token.WriteTo(Raw);
            if not Token.IsValue() or (CopyStr(Raw, 1, 1) <> '"') then
                exit(Invalid(Argument, Name));
            Value := Token.AsValue().AsText();
            if (StrLen(Value) > Maximum) or (Value.Trim() = '') then
                exit(Invalid(Argument, Name));
        end;
        if Required and (Value = '') then
            exit(Refuse(Argument, "Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingLbl, Name), Name, FormatNextLbl));
        exit(true);
    end;

    /// <summary>Reads one required ISO date.</summary>
    internal procedure ReadDate(Request: JsonObject; Name: Text; var Argument: Record "Message Argument ori"; var Value: Date): Boolean
    var
        Raw: Text;
    begin
        if not ReadText(Request, Name, 10, true, Argument, Raw) then
            exit(false);
        if not Evaluate(Value, Raw, 9) then
            exit(Invalid(Argument, Name));
        if (Value = 0D) or (Format(Value, 0, 9) <> Raw) then
            exit(Invalid(Argument, Name));
        exit(true);
    end;

    local procedure Invalid(var Argument: Record "Message Argument ori"; Parameter: Text): Boolean
    begin
        exit(Refuse(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(InvalidLbl, Parameter), Parameter, FormatNextLbl));
    end;

    local procedure NotFound(var Argument: Record "Message Argument ori"): Boolean
    begin
        exit(Refuse(Argument, "Bifrost Error Code ori"::RecordNotFound, NotFoundLbl, 'no/systemId', LookupNextLbl));
    end;

    local procedure FilterNotFound(var Argument: Record "Message Argument ori"): Boolean
    begin
        exit(Refuse(Argument, "Bifrost Error Code ori"::RecordNotFound, FilterNotFoundLbl, 'noFilter', LookupNextLbl));
    end;

    local procedure Conflict(var Argument: Record "Message Argument ori"): Boolean
    begin
        exit(Refuse(Argument, "Bifrost Error Code ori"::ConflictingIdentifiers, ConflictLbl, 'no/systemId', LookupNextLbl));
    end;

    local procedure Blocked(var Argument: Record "Message Argument ori"): Boolean
    begin
        exit(Refuse(Argument, "Bifrost Error Code ori"::PreconditionFailed, BlockedLbl, 'no/systemId', BlockedNextLbl));
    end;

    /// <summary>Names the zero-based request line in shared selector and format refusals.</summary>
    internal procedure SetLineIndex(Index: Integer)
    begin
        LinePrefix := Format(Index, 0, 9);
    end;

    local procedure Refuse(var Argument: Record "Message Argument ori"; ErrorCode: Enum "Bifrost Error Code ori"; MessageText: Text; Parameter: Text; NextStep: Text): Boolean
    begin
        if LinePrefix <> '' then begin
            MessageText := StrSubstNo(LineLbl, LinePrefix, MessageText);
            Parameter := 'lines[' + LinePrefix + '].' + Parameter;
        end;
        Argument.RespondWithError(ErrorCode, MessageText, Parameter, '', '', NextStep);
        exit(false);
    end;
}
