namespace Origo.Bifrost.Manufacturing;

using Origo.Bifrost;

/// <summary>English public help for calendar calculation.</summary>
codeunit 10077133 "Mfg Capacity Calc Contract ori"
{
    Access = Internal;

    /// <summary>Declares a synchronous JSON read.</summary>
    internal procedure GetEnvelope(var Envelope: JsonObject)
    var
        Subject: JsonObject;
    begin
        Subject.Add('use', 'notUsed');
        Envelope.Add('subject', Subject);
        Envelope.Add('dataRequired', true);
        Envelope.Add('version', '1.0');
        Envelope.Add('contentType', 'text/json');
    end;

    /// <summary>Describes the selected capacity center.</summary>
    internal procedure GetTarget(var Target: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(Contract.TargetEntry('data.no', 'code', 'Work or machine center number, together with type.'));
        Target.Add(Contract.TargetEntry('data.systemId', 'guid', 'Center SystemId instead of no.'));
        Target.Add(Contract.TargetEntry('data.noFilter', 'text', 'Filter on center numbers, to calculate several centers in one call. Send exactly one of no, systemId or noFilter.'));
    end;

    /// <summary>Documents all accepted parameters.</summary>
    internal procedure GetParameters(var Parameters: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(Contract.Parameter('type', 'string', true, 'workCenter or machineCenter; case-sensitive.'));
        Parameters.Add(Contract.Parameter('no', 'string', false, 'Nonblank center number, at most 20 characters. Send exactly one of no, systemId or noFilter.'));
        Parameters.Add(Contract.Parameter('systemId', 'string', false, 'Nonzero center GUID, at most 38 characters; send exactly one of no, systemId or noFilter. A no and systemId of different centers returns ConflictingIdentifiers; a matching pair returns InvalidParameterFormat.'));
        Parameters.Add(Contract.Parameter('noFilter', 'string', false, 'Business Central filter on center numbers, for example WC-0* or WC-01|WC-02, at most 250 characters. All matching centers of the given type are calculated in one call: if one is blocked, has no shop calendar or fails, nothing is changed. No match returns RecordNotFound; combining it with no or systemId returns InvalidParameterFormat.'));
        Parameters.Add(Contract.Parameter('startingDate', 'string', true, 'Inclusive first date, YYYY-MM-DD.'));
        Parameters.Add(Contract.Parameter('endingDate', 'string', true, 'Inclusive last date, YYYY-MM-DD, on or after startingDate.'));
    end;

    /// <summary>Documents units and arithmetic.</summary>
    internal procedure GetResponse(var Response: JsonObject)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
        Fields: JsonArray;
    begin
        Fields.Add(Contract.ResponseField('status', 'string', 'Success or the standard Error envelope.'));
        Fields.Add(Contract.ResponseField('type', 'string', 'workCenter or machineCenter.'));
        Fields.Add(Contract.ResponseField('no', 'string', 'Calculated center number. Without noFilter only; with noFilter see centers.'));
        Fields.Add(Contract.ResponseField('systemId', 'string', 'Calculated center SystemId. Without noFilter only.'));
        Fields.Add(Contract.ResponseField('startingDate', 'string', 'First calculated date.'));
        Fields.Add(Contract.ResponseField('endingDate', 'string', 'Last calculated date.'));
        Fields.Add(Contract.ResponseField('capacityUnitOfMeasure', 'string', 'Capacity unit of the work center; machine centers use the unit of their work center. Without noFilter only.'));
        Fields.Add(Contract.ResponseField('entriesCreated', 'integer', 'Number of calendar entries the center has in the range after the calculation. Without noFilter only.'));
        Fields.Add(Contract.ResponseField('totalCapacity', 'decimal', 'Sum of effective capacity of those entries in capacityUnitOfMeasure. Without noFilter only.'));
        Fields.Add(Contract.ResponseField('noFilter', 'string', 'The filter that was applied. With noFilter only.'));
        Fields.Add(Contract.ResponseField('centersCalculated', 'integer', 'Number of centers calculated. With noFilter only.'));
        Fields.Add(Contract.ResponseField('centers', 'array', 'One object per calculated center, ordered by number, with no, systemId, capacityUnitOfMeasure, entriesCreated and totalCapacity. With noFilter only.'));
        Response.Add('fields', Fields);
    end;

    /// <summary>Documents refusals and recovery guidance.</summary>
    internal procedure GetErrors(var Errors: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::MissingParameter, 'A required parameter or center identity is missing.', 'Send type, one of no, systemId or noFilter, startingDate and endingDate.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::InvalidParameterFormat, 'A parameter is blank, has the wrong JSON type, length or format, more than one of no, systemId and noFilter is supplied, noFilter is not a valid filter, or the date range is reversed.', 'Use the documented formats, exactly one center selector and a non-reversed date range.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::UnknownParameter, 'An undeclared parameter was supplied.', 'Remove the unknown key.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::RecordNotFound, 'The center or parent work center was not found, or no center matches noFilter.', 'Read the centers with Data.Records.Get and correct the identifiers.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::ConflictingIdentifiers, 'Supplied identifiers refer to different centers.', 'Send identifiers for the same center.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PermissionDenied, 'Manufacturing write access is missing.', 'Ask an administrator to assign Bifrost Full with Manufacturing access.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'A selected center or its work center is blocked, the work center has no shop calendar, or the call asked to omit the commit.', 'Resolve the blocked center or leave it out of noFilter, set a shop calendar on the work center, or run without omitting the commit.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::BusinessCentralError, 'Business Central rejected the calculation; nothing was changed.', 'Correct the shop calendar or center named in the error and retry.'));
    end;

    /// <summary>Declares an idempotent read with no confirmation.</summary>
    internal procedure GetEffect(var Effect: JsonObject)
    begin
        Effect.Add('effect', 'write');
        Effect.Add('idempotent', true);
        Effect.Add('permissionSet', 'BIFROST Mfg ori or BIFROST Full ori');
        Effect.Add('changes', 'Deletes and rebuilds the calendar entries of the selected centers in the date range from the shop calendar, as Business Central does, and commits. Running it again gives the same entries. Calculation re-applies absences (the Updated flag) as Business Central does; absence entries are never inserted, deleted or edited by the user-entered fields. Nothing outside the selected centers and dates changes.');
    end;

    /// <summary>Links to center discovery and scheduling.</summary>
    internal procedure GetRelated(var Related: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Related.Add(Contract.RelatedEntry('Data.Records.Set', 'Create work and machine centers and their shop calendar before calculating.'));
        Related.Add(Contract.RelatedEntry('Manufacturing.CapacityLoad.Get', 'Read capacity and load per period after calculating.'));
        Related.Add(Contract.RelatedEntry('Manufacturing.ProductionOrder.Refresh', 'Schedule a production order routing on the calculated calendar.'));
    end;

    /// <summary>Explains when to read load.</summary>
    internal procedure GetWorkflow(var Workflow: JsonObject)
    begin
        Workflow.Add('text', 'Create the center with a shop calendar, calculate its calendar for the dates you plan, then refresh production orders and read capacity load.');
    end;

    /// <summary>Provides a complete request example.</summary>
    internal procedure GetExamples(var Examples: JsonArray)
    var
        Example: JsonObject;
        Request: JsonObject;
        Data: JsonObject;
    begin
        Example.Add('title', 'Calculate a work center calendar for December');
        Request.Add('type', 'Manufacturing.CapacityCalendar.Calculate');
        Data.Add('type', 'workCenter');
        Data.Add('no', 'WC-01');
        Data.Add('startingDate', '2026-12-01');
        Data.Add('endingDate', '2026-12-31');
        Request.Add('data', Data);
        Example.Add('request', Request);
        Examples.Add(Example);
        Clear(Example);
        Clear(Request);
        Clear(Data);
        Example.Add('title', 'Calculate all machine centers whose number starts with MC-1');
        Request.Add('type', 'Manufacturing.CapacityCalendar.Calculate');
        Data.Add('type', 'machineCenter');
        Data.Add('noFilter', 'MC-1*');
        Data.Add('startingDate', '2026-12-01');
        Data.Add('endingDate', '2026-12-31');
        Request.Add('data', Data);
        Example.Add('request', Request);
        Examples.Add(Example);
    end;

    /// <summary>Returns an English overview in every session language.</summary>
    internal procedure GetOverview(var Overview: Text)
    var
        OverviewLbl: Label 'Calculate the calendar entries of one or several work or machine centers for a date range from their shop calendars.', Locked = true;
    begin
        Overview := OverviewLbl;
    end;

    /// <summary>Documents zero capacity and precision.</summary>
    internal procedure GetNotes(var Notes: Text)
    var
        NotesLbl: Label 'Entries of the selected centers in the range are deleted and rebuilt, so running the calculation twice gives the same entries. The work center must have a shop calendar. Machine centers follow the shop calendar of their work center. Calculation re-applies absences (the Updated flag) as Business Central does. With noFilter all matching centers are calculated or none. The call always commits and cannot run with the commit omitted.', Locked = true;
    begin
        Notes := NotesLbl;
    end;
}
