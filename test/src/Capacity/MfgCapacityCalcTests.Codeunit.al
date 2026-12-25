namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.WorkCenter;
using Origo.Bifrost;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue 70 Calculate: rebuild twice gives the same entries, absences keep user-entered fields, order refresh uses the new entries (issue 76), noFilter, refusals, languages, restricted roles.</summary>
codeunit 97677 "Mfg Capacity Calc Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Fixture: Codeunit "Mfg Capacity Test Lib ori";
        LogFixture: Codeunit "Mfg Reopen Fixture ori";
        Data: Codeunit "Mfg Test Data ori";
        Assert: Codeunit "Library Assert";
        PrefixTok: Label 'X30CAPT', Locked = true;
        SliceTok: Label '%1|%2|%3|%4|%5|%6|%7|%8|%9;', Locked = true;

    [Test]
    procedure AC01_WorkCenterTwiceSameEntriesAbsencesKept()
    begin
        CheckTwice(false);
    end;

    [Test]
    procedure AC01_MachineCenterTwiceSameEntriesAbsencesKept()
    begin
        CheckTwice(true);
    end;

    local procedure CheckTwice(IsMachine: Boolean)
    var
        Response: JsonObject;
        Request: JsonObject;
        Languages: List of [Integer];
        LanguageId: Integer;
        AbsenceBefore: Text;
        OutsideBefore: Text;
        Expected: Text;
    begin
        // Shop calendar 08:00-17:00 every day; the center gets capacity 2 at 80 % efficiency, in hours.
        Fixture.Seed(PrefixTok, IsMachine);
        DeleteAbsences();
        SetCapacity(IsMachine, 2, 80);
        AddAbsences(IsMachine);
        Expected := ExpectedCalendar(IsMachine);
        Assert.AreNotEqual(Expected, CalendarKeys(IsMachine, WorkDate(), WorkDate() + 3), 'The seeded calendar differs, so the calculation must rebuild it.');
        AbsenceBefore := AbsenceFields(IsMachine, WorkDate(), WorkDate() + 3);
        OutsideBefore := OutsideSnapshot(IsMachine);
        Request := Calculate(IsMachine, WorkDate(), WorkDate() + 3);
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityCalendar.Calculate", Request, LanguageId, false);
            Assert.AreEqual('Success', Data.TextValue(Response, 'status'), 'Calculate succeeds.');
            Assert.AreEqual(Expected, CalendarKeys(IsMachine, WorkDate(), WorkDate() + 3), 'Calendar entries have the expected slices, capacity and absence after every run.');
            Assert.AreEqual(8, Data.NumberValue(Response, 'entriesCreated'), 'Entry count in response.');
            Assert.AreEqual(55.2, Data.NumberValue(Response, 'totalCapacity'), 'Total capacity in response.');
            Assert.AreEqual(PrefixTok, Data.TextValue(Response, 'capacityUnitOfMeasure'), 'Capacity unit.');
            Assert.IsFalse(Response.Contains('centers'), 'A single center answer has no centers array.');
            Assert.AreEqual(AbsenceBefore, AbsenceFields(IsMachine, WorkDate(), WorkDate() + 3), 'Absence identity and user-entered fields are unchanged.');
            Assert.IsTrue(AllUpdated(IsMachine, WorkDate(), WorkDate() + 3), 'Native calculation re-applies absences in scope.');
            Assert.AreEqual(OutsideBefore, OutsideSnapshot(IsMachine), 'Calendar and absence rows outside the center and dates are untouched.');
        end;
        DeleteAbsences();
        Fixture.Cleanup(PrefixTok);
    end;

    /// <summary>Hand-calculated result: hours x (capacity - absence) and 80 % of it, split where an absence starts or ends.</summary>
    local procedure ExpectedCalendar(IsMachine: Boolean) Result: Text
    begin
        Result := ExpectedSlice(IsMachine, 0, '08:00:00', '17:00:00', '18', '14.4', '0');
        Result += ExpectedSlice(IsMachine, 1, '08:00:00', '09:00:00', '2', '1.6', '0');
        Result += ExpectedSlice(IsMachine, 1, '09:00:00', '10:00:00', '0', '0', '2');
        Result += ExpectedSlice(IsMachine, 1, '10:00:00', '17:00:00', '14', '11.2', '0');
        Result += ExpectedSlice(IsMachine, 2, '08:00:00', '09:00:00', '2', '1.6', '0');
        Result += ExpectedSlice(IsMachine, 2, '09:00:00', '10:00:00', '1', '0.8', '1');
        Result += ExpectedSlice(IsMachine, 2, '10:00:00', '17:00:00', '14', '11.2', '0');
        Result += ExpectedSlice(IsMachine, 3, '08:00:00', '17:00:00', '18', '14.4', '0');
    end;

    local procedure ExpectedSlice(IsMachine: Boolean; DayOffset: Integer; FromTime: Text; ToTime: Text; Total: Text; Effective: Text; AbsenceCapacity: Text): Text
    begin
        if IsMachine then
            exit(StrSubstNo(SliceTok, 'machine', PrefixTok + '-M', Format(WorkDate() + DayOffset, 0, 9), PrefixTok, FromTime, ToTime, Total, Effective, AbsenceCapacity));
        exit(StrSubstNo(SliceTok, 'work', PrefixTok, Format(WorkDate() + DayOffset, 0, 9), PrefixTok, FromTime, ToTime, Total, Effective, AbsenceCapacity));
    end;

    [Test]
    procedure AC01_WorkCenterRefreshSchedulesOnCalculatedEntries()
    begin
        CheckRefresh(false);
    end;

    [Test]
    procedure AC01_MachineCenterRefreshSchedulesOnCalculatedEntries()
    begin
        CheckRefresh(true);
    end;

    /// <summary>Issue 76: the fixture need starts at 08:00. The shop calendar then opens at 12:00, which only Calculate carries over to the calendar entries.</summary>
    local procedure CheckRefresh(IsMachine: Boolean)
    var
        Order: Record "Production Order";
        Manufacturing: Codeunit "Library - Manufacturing";
    begin
        Fixture.Seed(PrefixTok, IsMachine);
        CheckNeed(IsMachine, 080000T, 090000T);
        MoveWorkingDays(120000T, 170000T);
        CalculateCalendar(IsMachine);
        Order.Get(Order.Status::Released, PrefixTok);
        Manufacturing.RefreshProdOrder(Order, true, false, true, false, false);
        CheckNeed(IsMachine, 120000T, 130000T);
        Fixture.Cleanup(PrefixTok);
    end;

    local procedure CalculateCalendar(IsMachine: Boolean)
    var
        Response: JsonObject;
    begin
        Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityCalendar.Calculate", Calculate(IsMachine, WorkDate(), WorkDate() + 3), 1033, false);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), 'Calculate succeeds.');
    end;

    local procedure MoveWorkingDays(StartingTime: Time; EndingTime: Time)
    var
        WorkingDay: Record "Shop Calendar Working Days";
        DayNo: Integer;
    begin
        WorkingDay.SetRange("Shop Calendar Code", PrefixTok);
        WorkingDay.DeleteAll();
        for DayNo := 0 to 6 do begin
            WorkingDay.Init();
            WorkingDay."Shop Calendar Code" := PrefixTok;
            WorkingDay.Day := DayNo;
            WorkingDay."Work Shift Code" := PrefixTok;
            WorkingDay."Starting Time" := StartingTime;
            WorkingDay."Ending Time" := EndingTime;
            WorkingDay.Insert();
        end;
    end;

    /// <summary>The routing operation (quantity 1, run time 1 hour) has exactly one run need, on the expected center and time, inside an available calendar entry. The only other row is the empty setup need.</summary>
    local procedure CheckNeed(IsMachine: Boolean; ExpectedStart: Time; ExpectedEnd: Time)
    var
        Need: Record "Prod. Order Capacity Need";
        Entry: Record "Calendar Entry";
        ExpectedType: Enum "Capacity Type";
        ExpectedNo: Code[20];
    begin
        ExpectedType := ExpectedType::"Work Center";
        ExpectedNo := PrefixTok;
        if IsMachine then begin
            ExpectedType := ExpectedType::"Machine Center";
            ExpectedNo := PrefixTok + '-M';
        end;
        Need.SetRange(Status, Need.Status::Released);
        Need.SetRange("Prod. Order No.", PrefixTok);
        Need.SetRange("Operation No.", '10');
        // Forward scheduling also writes a setup need. The routing has no setup time, so that row is empty.
        Assert.AreEqual(2, Need.Count(), 'The operation has one setup need and one run need, and no other rows.');
        Need.SetRange("Time Type", Need."Time Type"::"Setup Time");
        Assert.AreEqual(1, Need.Count(), 'The operation has one setup need.');
        Need.FindFirst();
        Assert.AreEqual(0, Need."Allocated Time", 'The setup need has no allocated time.');
        Assert.AreEqual(Need."Starting Time", Need."Ending Time", 'The setup need has no length.');
        Need.SetRange("Time Type", Need."Time Type"::"Run Time");
        Assert.AreEqual(1, Need.Count(), 'The operation has one run need.');
        Need.FindFirst();
        Assert.AreEqual(ExpectedStart, Need."Starting Time", 'Capacity need starting time.');
        Assert.AreEqual(ExpectedEnd, Need."Ending Time", 'Capacity need ending time.');
        Assert.AreEqual(WorkDate(), Need.Date, 'Capacity need date.');
        Assert.AreEqual(ExpectedType, Need.Type, 'Capacity need center type.');
        Assert.AreEqual(ExpectedNo, Need."No.", 'Capacity need center number.');
        Assert.AreEqual(PrefixTok, Need."Work Center No.", 'Capacity need work center.');
        ApplyCalendarFilter(Entry, IsMachine, Need.Date, Need.Date);
        Entry.SetFilter("Starting Time", '<=%1', Need."Starting Time");
        Entry.SetFilter("Ending Time", '>=%1', Need."Ending Time");
        Entry.SetFilter("Capacity (Effective)", '>0');
        Assert.IsFalse(Entry.IsEmpty(), 'An available calendar entry of the center contains the capacity need.');
    end;

    [Test]
    procedure AC01_NoFilterCalculatesMatchingWorkCenters()
    begin
        CheckFilter(false, PrefixTok, PrefixTok + '2');
    end;

    [Test]
    procedure AC01_NoFilterCalculatesMatchingMachineCenters()
    begin
        CheckFilter(true, PrefixTok + '-M', PrefixTok + '-M2');
    end;

    local procedure CheckFilter(IsMachine: Boolean; FirstNo: Code[20]; SecondNo: Code[20])
    var
        Response: JsonObject;
        Request: JsonObject;
        Token: JsonToken;
        Centers: JsonArray;
        Languages: List of [Integer];
        LanguageId: Integer;
        UnselectedBefore: Text;
    begin
        SeedFilterCenters();
        UnselectedBefore := CenterSnapshot(IsMachine, UnselectedNo(IsMachine)) + CenterSnapshot(not IsMachine, UnselectedNo(not IsMachine));
        Request := CalculateFilter(IsMachine, FirstNo + '*');
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityCalendar.Calculate", Request, LanguageId, false);
            Assert.AreEqual('Success', Data.TextValue(Response, 'status'), 'Calculate with noFilter succeeds.');
            Assert.AreEqual(FirstNo + '*', Data.TextValue(Response, 'noFilter'), 'Applied filter.');
            Assert.AreEqual(2, Data.NumberValue(Response, 'centersCalculated'), 'Number of centers.');
            Assert.IsFalse(Response.Contains('no'), 'Center identity is reported per center.');
            Response.Get('centers', Token);
            Centers := Token.AsArray();
            Assert.AreEqual(2, Centers.Count(), 'One result per matching center.');
            // Four days of nine hours at capacity 1 and capacity 3.
            CheckCenter(Centers, 0, IsMachine, FirstNo, 36);
            CheckCenter(Centers, 1, IsMachine, SecondNo, 108);
            Assert.AreEqual(UnselectedBefore, CenterSnapshot(IsMachine, UnselectedNo(IsMachine)) + CenterSnapshot(not IsMachine, UnselectedNo(not IsMachine)), 'Centers outside the filter are untouched.');
        end;
        CleanupFilterCenters();
    end;

    local procedure CheckCenter(Centers: JsonArray; Index: Integer; IsMachine: Boolean; ExpectedNo: Code[20]; ExpectedCapacity: Decimal)
    var
        Center: Record "Work Center";
        Machine: Record "Machine Center";
        Entry: Record "Calendar Entry";
        Token: JsonToken;
        ExpectedId: Guid;
    begin
        Centers.Get(Index, Token);
        if IsMachine then begin
            Machine.Get(ExpectedNo);
            ExpectedId := Machine.SystemId;
        end else begin
            Center.Get(ExpectedNo);
            ExpectedId := Center.SystemId;
        end;
        Assert.AreEqual(ExpectedNo, Data.TextValue(Token.AsObject(), 'no'), 'Center number.');
        Assert.AreEqual(Format(ExpectedId, 0, 4).ToLower(), Data.TextValue(Token.AsObject(), 'systemId'), 'Center SystemId.');
        Assert.AreEqual(PrefixTok, Data.TextValue(Token.AsObject(), 'capacityUnitOfMeasure'), 'Capacity unit.');
        Assert.AreEqual(4, Data.NumberValue(Token.AsObject(), 'entriesCreated'), 'Entries per center.');
        Assert.AreEqual(ExpectedCapacity, Data.NumberValue(Token.AsObject(), 'totalCapacity'), 'Capacity per center.');
        ApplyCenterFilter(Entry, IsMachine, ExpectedNo);
        Entry.SetRange(Date, WorkDate(), WorkDate() + 3);
        Assert.AreEqual(4, Entry.Count(), 'Calendar entries stored per center.');
        Entry.CalcSums("Capacity (Effective)");
        Assert.AreEqual(ExpectedCapacity, Entry."Capacity (Effective)", 'Capacity stored per center.');
    end;

    [Test]
    procedure AC04_NoFilterRefusals()
    var
        Center: Record "Work Center";
        Request: JsonObject;
        Before: Text;
    begin
        SeedFilterCenters();
        Center.Get(PrefixTok);
        Before := FilterSnapshot();
        Refuse(CalculateFilter(false, 'X30NOPE*'), 'RecordNotFound');
        Refuse(CalculateFilter(true, 'X30NOPE*'), 'RecordNotFound');
        Refuse(CalculateFilter(false, '(' + PrefixTok), 'InvalidParameterFormat');
        Refuse(CalculateFilter(false, ' '), 'InvalidParameterFormat');
        Refuse(CalculateFilter(false, PadStr('X', 251, 'X')), 'InvalidParameterFormat');
        Request := CalculateFilter(false, PrefixTok + '*');
        Request.Add('no', PrefixTok);
        Refuse(Request, 'InvalidParameterFormat');
        Request := CalculateFilter(false, PrefixTok + '*');
        Request.Add('systemId', Format(Center.SystemId, 0, 4));
        Refuse(Request, 'InvalidParameterFormat');
        Assert.AreEqual(Before, FilterSnapshot(), 'Refused selectors change nothing.');
        // One center that cannot be calculated refuses the whole request.
        Center.Get(PrefixTok + '2');
        Center.Blocked := true;
        Center.Modify();
        Refuse(CalculateFilter(false, PrefixTok + '*'), 'PreconditionFailed');
        Center.Blocked := false;
        Center."Shop Calendar Code" := '';
        Center.Modify();
        Refuse(CalculateFilter(false, PrefixTok + '*'), 'PreconditionFailed');
        BlockSecondMachine();
        Refuse(CalculateFilter(true, PrefixTok + '-M*'), 'PreconditionFailed');
        // Business Central rejects the second center after the first one was rebuilt: everything rolls back.
        Center."Shop Calendar Code" := PrefixTok;
        Center.Capacity := 0;
        Center.Modify();
        Refuse(CalculateFilter(false, PrefixTok + '*'), 'BusinessCentralError');
        Assert.AreEqual(Before, FilterSnapshot(), 'A failing center leaves every calendar unchanged.');
        CleanupFilterCenters();
    end;

    local procedure BlockSecondMachine()
    var
        Machine: Record "Machine Center";
    begin
        Machine.Get(PrefixTok + '-M2');
        Machine.Blocked := true;
        Machine.Modify();
    end;

    local procedure SeedFilterCenters()
    var
        ShopCalendar: Codeunit "Shop Calendar Management";
    begin
        CleanupFilterCenters();
        Fixture.Seed(PrefixTok, false);
        AddWorkCenter(PrefixTok + '2', 3);
        AddWorkCenter(UnselectedNo(false), 1);
        AddMachineCenter(PrefixTok + '-M2', 3);
        AddMachineCenter(UnselectedNo(true), 1);
        ShopCalendar.CalculateSchedule("Capacity Type"::"Work Center", UnselectedNo(false), UnselectedNo(false), WorkDate(), WorkDate() + 3);
        ShopCalendar.CalculateSchedule("Capacity Type"::"Machine Center", UnselectedNo(true), PrefixTok, WorkDate(), WorkDate() + 3);
    end;

    local procedure AddWorkCenter(CenterNo: Code[20]; CenterCapacity: Decimal)
    var
        Center: Record "Work Center";
    begin
        Center.Get(PrefixTok);
        Center."No." := CenterNo;
        Center.Capacity := CenterCapacity;
        Clear(Center.SystemId);
        Center.Insert();
    end;

    local procedure AddMachineCenter(CenterNo: Code[20]; CenterCapacity: Decimal)
    var
        Machine: Record "Machine Center";
    begin
        Machine.Get(PrefixTok + '-M');
        Machine."No." := CenterNo;
        Machine.Capacity := CenterCapacity;
        Clear(Machine.SystemId);
        Machine.Insert();
    end;

    local procedure UnselectedNo(IsMachine: Boolean): Code[20]
    begin
        if IsMachine then
            exit('X30OTHER-M');
        exit('X30OTHER');
    end;

    local procedure CleanupFilterCenters()
    var
        Center: Record "Work Center";
        Machine: Record "Machine Center";
        Entry: Record "Calendar Entry";
    begin
        Entry.SetFilter("No.", '%1|%2|%3|%4', PrefixTok + '2', PrefixTok + '-M2', UnselectedNo(false), UnselectedNo(true));
        Entry.DeleteAll();
        Center.SetFilter("No.", '%1|%2', PrefixTok + '2', UnselectedNo(false));
        Center.DeleteAll();
        Machine.SetFilter("No.", '%1|%2', PrefixTok + '-M2', UnselectedNo(true));
        Machine.DeleteAll();
        Fixture.Cleanup(PrefixTok);
    end;

    local procedure ApplyCenterFilter(var Entry: Record "Calendar Entry"; IsMachine: Boolean; CenterNo: Code[20])
    begin
        if IsMachine then
            Entry.SetRange("Capacity Type", Entry."Capacity Type"::"Machine Center")
        else
            Entry.SetRange("Capacity Type", Entry."Capacity Type"::"Work Center");
        Entry.SetRange("No.", CenterNo);
    end;

    local procedure CenterSnapshot(IsMachine: Boolean; CenterNo: Code[20]) Result: Text
    var
        Entry: Record "Calendar Entry";
    begin
        ApplyCenterFilter(Entry, IsMachine, CenterNo);
        if Entry.FindSet() then
            repeat
                Result += EntryText(Entry) + Format(Entry.SystemId) + Format(Entry.SystemModifiedAt, 0, 9);
            until Entry.Next() = 0;
    end;

    local procedure FilterSnapshot(): Text
    begin
        exit(CenterSnapshot(false, PrefixTok) + CenterSnapshot(false, PrefixTok + '2') + CenterSnapshot(false, UnselectedNo(false)) +
            CenterSnapshot(true, PrefixTok + '-M') + CenterSnapshot(true, PrefixTok + '-M2') + CenterSnapshot(true, UnselectedNo(true)));
    end;

    local procedure CalculateFilter(IsMachine: Boolean; CenterFilter: Text) Result: JsonObject
    begin
        Result := Calculate(IsMachine, WorkDate(), WorkDate() + 3);
        Result.Remove('no');
        Result.Add('noFilter', CenterFilter);
    end;

    local procedure SetCapacity(IsMachine: Boolean; NewCapacity: Decimal; NewEfficiency: Decimal)
    var
        Center: Record "Work Center";
        Machine: Record "Machine Center";
    begin
        if IsMachine then begin
            Machine.Get(PrefixTok + '-M');
            Machine.Capacity := NewCapacity;
            Machine.Efficiency := NewEfficiency;
            Machine.Modify();
        end else begin
            Center.Get(PrefixTok);
            Center.Capacity := NewCapacity;
            Center.Efficiency := NewEfficiency;
            Center.Modify();
        end;
    end;

    local procedure DeleteAbsences()
    var
        Absence: Record "Calendar Absence Entry";
    begin
        Absence.SetRange(Description, 'X70 absence');
        Absence.DeleteAll();
    end;

    [Test]
    procedure AC04_Refusals()
    var
        Center: Record "Work Center";
        Other: Record "Work Center";
        Request: JsonObject;
    begin
        Fixture.Seed(PrefixTok, false);
        Refuse(Calculate(false, WorkDate() + 3, WorkDate()), 'InvalidParameterFormat');
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Add('extra', 'x');
        Refuse(Request, 'UnknownParameter');
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Replace('no', 'X30NOPE');
        Refuse(Request, 'RecordNotFound');
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Remove('no');
        Refuse(Request, 'MissingParameter');
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Remove('endingDate');
        Refuse(Request, 'MissingParameter');
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Replace('startingDate', '2026-13-45');
        Refuse(Request, 'InvalidParameterFormat');
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Replace('type', 'bogus');
        Refuse(Request, 'InvalidParameterFormat');
        Other."No." := 'X30CAP2';
        Other.Insert();
        Request := Calculate(false, WorkDate(), WorkDate() + 1);
        Request.Add('systemId', Format(Other.SystemId, 0, 4));
        Refuse(Request, 'ConflictingIdentifiers');
        Other.Delete();
        Center.Get(PrefixTok);
        Center."Shop Calendar Code" := '';
        Center.Modify();
        Refuse(Calculate(false, WorkDate(), WorkDate() + 1), 'PreconditionFailed');
        Center."Shop Calendar Code" := PrefixTok;
        Center.Blocked := true;
        Center.Modify();
        Refuse(Calculate(false, WorkDate(), WorkDate() + 1), 'PreconditionFailed');
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure AC05_ReadRoleDeniedMfgRoleAllowed()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        MessageId: Guid;
        Languages: List of [Integer];
        LanguageId: Integer;
        Pass: Integer;
        Before: Text;
        Raw: Text;
    begin
        Fixture.Seed(PrefixTok, false);
        Languages.Add(1033);
        Languages.Add(1039);
        Before := CalendarFull(false, WorkDate() - 30, WorkDate() + 30);
        for Pass := 1 to 2 do
            foreach LanguageId in Languages do begin
                LowerPermissions.SetExactPermissionSet('BIFROST API ori');
                LowerPermissions.AddPermissionSet('D365 BASIC');
                LowerPermissions.AddPermissionSet('D365 READ');
                LowerPermissions.AddPermissionSet('Mfg Cap NoGrant ori');
                if Pass = 1 then
                    LowerPermissions.AddPermissionSet('BIFROST Read ori')
                else
                    LowerPermissions.AddPermissionSet('BIFROST Mfg ori');
                Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityCalendar.Calculate", Calculate(false, WorkDate(), WorkDate() + 1), LanguageId, false, MessageId);
                LowerPermissions.SetOutsideO365Scope();
                if Pass = 1 then begin
                    Data.AssertRefusal(Response, 'PermissionDenied');
                    LogFixture.AssertLoggedError(MessageId, 'PermissionDenied');
                    Assert.AreEqual(Before, CalendarFull(false, WorkDate() - 30, WorkDate() + 30), 'Denied call changes no calendar entry.');
                end else begin
                    Response.WriteTo(Raw);
                    Assert.AreEqual('Success', Data.TextValue(Response, 'status'), 'Write role calculates under restricted permissions. ' + Raw);
                end;
            end;
        Fixture.Cleanup(PrefixTok);
    end;

    [Test]
    procedure C2_HelpEnglishAndDiscoveryLocalized()
    var
        Contract: Interface "Msg Contract ori";
        Discovery: Interface "Msg Discovery ori";
        Kind: Enum "Message Type ori";
        Notes: Text;
        English: Text;
        Description: Text;
        PreviousLanguage: Integer;
    begin
        Kind := Kind::"Manufacturing.CapacityCalendar.Calculate";
        Contract := Kind;
        Discovery := Kind;
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Contract.GetNotes(Notes);
        English := Notes;
        Description := Discovery.GetSelectionDescription();
        GlobalLanguage(1039);
        Contract.GetNotes(Notes);
        Assert.AreEqual(English, Notes, 'Help is English in every language.');
        Assert.AreNotEqual(Description, Discovery.GetSelectionDescription(), 'Catalogue text is translated.');
        Assert.IsTrue(English.Contains('noFilter'), 'Help explains the filter selector.');
        Assert.IsTrue(English.Contains('re-applies absences'), 'Help names the absence re-application.');
        Assert.IsFalse(LowerCase(English).Contains('message type'), 'Help avoids the phrase message type.');
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure Calculate(IsMachine: Boolean; StartingDate: Date; EndingDate: Date) Result: JsonObject
    begin
        if IsMachine then begin
            Result.Add('type', 'machineCenter');
            Result.Add('no', PrefixTok + '-M');
        end else begin
            Result.Add('type', 'workCenter');
            Result.Add('no', PrefixTok);
        end;
        Result.Add('startingDate', Format(StartingDate, 0, 9));
        Result.Add('endingDate', Format(EndingDate, 0, 9));
    end;

    local procedure Refuse(Request: JsonObject; ExpectedCode: Text)
    var
        Entry: Record "Calendar Entry";
        Before: Integer;
        Languages: List of [Integer];
        LanguageId: Integer;
        MessageId: Guid;
        Response: JsonObject;
    begin
        Before := Entry.Count();
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Response := Data.Invoke("Message Type ori"::"Manufacturing.CapacityCalendar.Calculate", Request, LanguageId, false, MessageId);
            Data.AssertRefusal(Response, ExpectedCode);
            LogFixture.AssertLoggedError(MessageId, ExpectedCode);
            Assert.AreEqual(Before, Entry.Count(), 'Refusal changes no calendar entry.');
        end;
    end;

    /// <summary>In scope: one absence already applied (whole capacity) and one not yet applied (half). Out of scope: other dates and the other center type.</summary>
    local procedure AddAbsences(IsMachine: Boolean)
    begin
        InsertAbsence(IsMachine, WorkDate() + 1, 2, true);
        InsertAbsence(IsMachine, WorkDate() + 2, 1, false);
        InsertAbsence(IsMachine, WorkDate() - 20, 1, true);
        InsertAbsence(IsMachine, WorkDate() + 4, 1, false);
        InsertAbsence(not IsMachine, WorkDate() + 1, 1, true);
        InsertAbsence(not IsMachine, WorkDate() + 2, 1, false);
    end;

    local procedure InsertAbsence(IsMachine: Boolean; AbsenceDate: Date; AbsenceCapacity: Decimal; Apply: Boolean)
    var
        Absence: Record "Calendar Absence Entry";
        Entry: Record "Calendar Entry";
        AbsenceManagement: Codeunit "Calendar Absence Management";
    begin
        Absence.Init();
        if IsMachine then begin
            Absence."Capacity Type" := Absence."Capacity Type"::"Machine Center";
            Absence.Validate("No.", PrefixTok + '-M');
        end else begin
            Absence."Capacity Type" := Absence."Capacity Type"::"Work Center";
            Absence.Validate("No.", PrefixTok);
        end;
        Absence.Validate(Date, AbsenceDate);
        Absence.Validate("Starting Time", 090000T);
        Absence.Validate("Ending Time", 100000T);
        Absence.Validate(Capacity, AbsenceCapacity);
        Absence.Description := 'X70 absence';
        Absence.Insert(true);
        Assert.AreEqual(CreateDateTime(AbsenceDate, 090000T), Absence."Starting Date-Time", 'Absence start is complete.');
        Assert.AreEqual(CreateDateTime(AbsenceDate, 100000T), Absence."Ending Date-Time", 'Absence end is complete.');
        if Apply then
            AbsenceManagement.UpdateAbsence(Absence);
        ApplyCalendarFilter(Entry, IsMachine, AbsenceDate, AbsenceDate);
        Entry.SetFilter("Absence Capacity", '>0');
        Assert.AreEqual(Apply, Absence.Updated, 'Absence Updated flag before the calculation.');
        Assert.AreEqual(Apply, not Entry.IsEmpty(), 'Absence is applied to the calendar only when requested.');
    end;

    local procedure ApplyAbsenceFilter(var Absence: Record "Calendar Absence Entry"; IsMachine: Boolean; FromDate: Date; ToDate: Date)
    begin
        if IsMachine then
            Absence.SetRange("Capacity Type", Absence."Capacity Type"::"Machine Center")
        else
            Absence.SetRange("Capacity Type", Absence."Capacity Type"::"Work Center");
        if IsMachine then
            Absence.SetRange("No.", PrefixTok + '-M')
        else
            Absence.SetRange("No.", PrefixTok);
        Absence.SetRange(Date, FromDate, ToDate);
    end;

    local procedure AbsenceFields(IsMachine: Boolean; FromDate: Date; ToDate: Date) Result: Text
    var
        Absence: Record "Calendar Absence Entry";
    begin
        ApplyAbsenceFilter(Absence, IsMachine, FromDate, ToDate);
        if Absence.FindSet() then
            repeat
                Result += AbsenceText(Absence);
            until Absence.Next() = 0;
    end;

    local procedure AbsenceText(Absence: Record "Calendar Absence Entry"): Text
    begin
        exit(StrSubstNo('%1|%2|%3|%4|%5|%6|%7|%8|', Absence."Capacity Type".AsInteger(), Absence."No.", Format(Absence.Date, 0, 9), Format(Absence."Starting Time", 0, 9), Format(Absence."Ending Time", 0, 9), Absence."Work Center No.", Absence."Work Center Group Code", Format(Absence.Capacity, 0, 9)) +
            StrSubstNo('%1|%2|%3|%4;', Format(Absence."Starting Date-Time", 0, 9), Format(Absence."Ending Date-Time", 0, 9), Absence.Description, Absence.SystemId));
    end;

    /// <summary>Every calendar and absence row of the fixture work center and its machine that is outside the calculated center or dates, with system metadata.</summary>
    local procedure OutsideSnapshot(IsMachine: Boolean) Result: Text
    var
        Entry: Record "Calendar Entry";
        Absence: Record "Calendar Absence Entry";
        ScopeType: Enum "Capacity Type";
    begin
        ScopeType := ScopeType::"Work Center";
        if IsMachine then
            ScopeType := ScopeType::"Machine Center";
        Entry.SetRange("Work Center No.", PrefixTok);
        if Entry.FindSet() then
            repeat
                if (Entry."Capacity Type" <> ScopeType) or (Entry.Date < WorkDate()) or (Entry.Date > WorkDate() + 3) then
                    Result += EntryText(Entry) + Format(Entry.SystemId) + Format(Entry.SystemModifiedAt, 0, 9);
            until Entry.Next() = 0;
        Absence.SetRange("Work Center No.", PrefixTok);
        if Absence.FindSet() then
            repeat
                if (Absence."Capacity Type" <> ScopeType) or (Absence.Date < WorkDate()) or (Absence.Date > WorkDate() + 3) then
                    Result += AbsenceText(Absence) + Format(Absence.Updated, 0, 9) + Format(Absence.SystemModifiedAt, 0, 9) + Format(Absence.SystemModifiedBy);
            until Absence.Next() = 0;
        Assert.IsTrue(Result.Contains('X70 absence'), 'The snapshot covers out-of-scope absences.');
    end;

    local procedure AllUpdated(IsMachine: Boolean; FromDate: Date; ToDate: Date): Boolean
    var
        Absence: Record "Calendar Absence Entry";
    begin
        ApplyAbsenceFilter(Absence, IsMachine, FromDate, ToDate);
        Absence.SetRange(Updated, false);
        exit(Absence.IsEmpty());
    end;

    local procedure ApplyCalendarFilter(var Entry: Record "Calendar Entry"; IsMachine: Boolean; FromDate: Date; ToDate: Date)
    begin
        if IsMachine then begin
            Entry.SetRange("Capacity Type", Entry."Capacity Type"::"Machine Center");
            Entry.SetRange("No.", PrefixTok + '-M');
        end else begin
            Entry.SetRange("Capacity Type", Entry."Capacity Type"::"Work Center");
            Entry.SetRange("No.", PrefixTok);
        end;
        Entry.SetRange(Date, FromDate, ToDate);
    end;

    local procedure CalendarKeys(IsMachine: Boolean; FromDate: Date; ToDate: Date) Result: Text
    var
        Entry: Record "Calendar Entry";
    begin
        ApplyCalendarFilter(Entry, IsMachine, FromDate, ToDate);
        if Entry.FindSet() then
            repeat
                Result += EntryText(Entry);
            until Entry.Next() = 0;
    end;

    local procedure EntryText(Entry: Record "Calendar Entry"): Text
    var
        Kind: Text;
    begin
        Kind := 'work';
        if Entry."Capacity Type" = Entry."Capacity Type"::"Machine Center" then
            Kind := 'machine';
        exit(StrSubstNo(SliceTok, Kind, Entry."No.", Format(Entry.Date, 0, 9), Entry."Work Shift Code", Format(Entry."Starting Time", 0, '<Hours24,2><Filler Character,0>:<Minutes,2>:<Seconds,2>'), Format(Entry."Ending Time", 0, '<Hours24,2><Filler Character,0>:<Minutes,2>:<Seconds,2>'), Format(Entry."Capacity (Total)", 0, 9), Format(Entry."Capacity (Effective)", 0, 9), Format(Entry."Absence Capacity", 0, 9)));
    end;

    local procedure CalendarFull(IsMachine: Boolean; FromDate: Date; ToDate: Date) Result: Text
    var
        Entry: Record "Calendar Entry";
    begin
        ApplyCalendarFilter(Entry, IsMachine, FromDate, ToDate);
        if Entry.FindSet() then
            repeat
                Result += StrSubstNo('%1|%2|%3;', CalendarKeys(IsMachine, Entry.Date, Entry.Date), Entry.SystemId, Entry.SystemModifiedAt);
            until Entry.Next() = 0;
    end;
}
