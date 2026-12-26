namespace Origo.Bifrost.Manufacturing;

using Origo.Bifrost;

/// <summary>English public help for native capacity journal posting.</summary>
codeunit 10077131 "Mfg Capacity Post Contract ori"
{
    Access = Internal;

    /// <summary>Declares a synchronous JSON posting request.</summary>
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

    /// <summary>Describes per-line center and optional production identities.</summary>
    internal procedure GetTarget(var Target: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(Contract.TargetEntry('data.lines[].no', 'code', 'Work or machine center number, with type; exactly one of no and systemId.'));
        Target.Add(Contract.TargetEntry('data.lines[].systemId', 'guid', 'Center SystemId instead of no.'));
    end;

    /// <summary>Documents strict linked line inputs and native posting requirements.</summary>
    internal procedure GetParameters(var Parameters: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
        LineParameters: JsonArray;
        LineSchema: JsonObject;
        LinesParameter: JsonObject;
    begin
        LinesParameter := Contract.Parameter('lines', 'array', true, 'Nonempty array. Each line requires type (workCenter or machineCenter), exactly one of no or systemId, and postingDate (YYYY-MM-DD). Unknown properties are refused, including inside lines.');
        LineParameters.Add(Contract.Parameter('type', 'string', true, 'workCenter or machineCenter, case-sensitive.'));
        LineParameters.Add(Contract.Parameter('no', 'string', false, 'Nonblank center number, maximum 20 characters; required unless systemId is supplied.'));
        LineParameters.Add(Contract.Parameter('systemId', 'string', false, 'Nonzero GUID, maximum 38 characters. Matching no plus systemId is InvalidParameterFormat; conflicting identifiers are ConflictingIdentifiers.'));
        LineParameters.Add(Contract.Parameter('postingDate', 'string', true, 'ISO date YYYY-MM-DD. Native BC checks the allowed posting period in General Ledger Setup and User Setup.'));
        LineParameters.Add(Contract.Parameter('documentNo', 'string', false, 'Nonblank document number, maximum 20 characters. Omit to use a generated document number for the isolated batch, which has no number series.'));
        LineParameters.Add(Contract.Parameter('prodOrderNo', 'string', false, 'Released production order, maximum 20 characters; required together with operationNo for every line.'));
        LineParameters.Add(Contract.Parameter('operationNo', 'string', false, 'Operation at the selected center, maximum 10 characters; supplied together with prodOrderNo.'));
        LineParameters.Add(Contract.Parameter('routingReferenceNo', 'integer', false, 'Nonnegative routing reference. Supply when several routing references use the operation at this center. Invalid without a linked order.'));
        LineParameters.Add(Contract.Parameter('setupTime', 'number', false, 'Nonnegative setup time in the returned capacityUnitOfMeasure. Default 0. Requires a linked released order.'));
        LineParameters.Add(Contract.Parameter('runTime', 'number', false, 'Nonnegative run time in capacityUnitOfMeasure. Default 0. Requires a linked released order.'));
        LineParameters.Add(Contract.Parameter('stopTime', 'number', false, 'Nonnegative stop time in capacityUnitOfMeasure. Default 0. Requires a linked released order and stopCode. This message type posts only lines linked to a Released production order, stop-time-only lines included.'));
        LineParameters.Add(Contract.Parameter('scrapQuantity', 'number', false, 'Nonnegative scrap quantity in the production item unit, not a time. Default 0. Requires a linked order. At least one quantity per line must be positive.'));
        LineParameters.Add(Contract.Parameter('stopCode', 'string', false, 'Existing stop code, maximum 10 characters. Required whenever stopTime is positive.'));
        LineSchema.Add('parameters', LineParameters);
        LinesParameter.Add('items', LineSchema);
        Parameters.Add(LinesParameter);
        Parameters.Add(Contract.Parameter('expectedCount', 'integer', true, 'Exact number of request lines. Posting is irreversible; omitted count returns ConfirmationRequired and a different count returns ConfirmationMismatch.'));
        Parameters.Add(Contract.Parameter('repeatAfterEntryNo', 'integer', false, 'Default 0. Capacity ledger entry number for an intentional additional posting: only matching entries with a higher Entry No. count as a repeat. Use the number from the repeat refusal. A negative value, a non-integer or a number above the last capacity ledger entry is InvalidParameterFormat. It never replaces expectedCount.'));
    end;

    /// <summary>Documents posted line counts and capacity units.</summary>
    internal procedure GetResponse(var Response: JsonObject)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
        Fields: JsonArray;
    begin
        Fields.Add(Contract.ResponseField('status', 'string', 'Success or the standard Error envelope.'));
        Fields.Add(Contract.ResponseField('postedLines', 'integer', 'Number of request lines posted.'));
        Fields.Add(Contract.ResponseField('capacityEntriesPosted', 'integer', 'Number of native capacity entries created; a line with stop and setup or run time may create multiple entries.'));
        Fields.Add(Contract.ResponseField('lines', 'array', 'Per line: zero-based lineIndex, center no, capacityUnitOfMeasure, documentNo and postingDate.'));
        Response.Add('fields', Fields);
    end;

    /// <summary>Documents refusals and native posting rollback.</summary>
    internal procedure GetErrors(var Errors: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::MissingParameter, 'Required line identity, date, paired order keys or linked stop code is absent.', 'Supply the missing field for the indicated zero-based line.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::InvalidParameterFormat, 'A value has the wrong JSON type, format or length; a quantity is negative or all quantities are zero; matching duplicate selectors were supplied.', 'Use the documented formats, exactly one center selector and at least one positive quantity per line. For repeatAfterEntryNo use the entry number from the repeat refusal.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::UnknownParameter, 'An undeclared top-level or line key was supplied.', 'Remove the unknown key.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::RecordNotFound, 'The center, released order operation, routing reference or stop code does not exist.', 'Read the records with Data.Records.Get and correct the indicated line.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::ConflictingIdentifiers, 'Center identifiers conflict or several routing references match the operation.', 'Send exactly one center identifier; supply routingReferenceNo for an ambiguous operation.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PermissionDenied, 'Manufacturing write or posting permission is missing.', 'Ask an administrator for BIFROST Mfg ori and BIFROST MfgPost ori.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'A center is blocked, an order is not Released, its operation uses another center, or the line is not linked to a production order. This message type posts only lines linked to a Released production order, stop-time-only lines included.', 'Send prodOrderNo and operationNo for a Released order, or use Manufacturing.ProductionJournal.Post; resolve blocked centers before retrying.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'A line is already posted: a capacity ledger entry that is not reversed has the same order, order line, operation, routing reference, center, posting date, times, scrap quantity and stop code, and the same documentNo when it was sent. The parameter names the first matching line as lines[n] and the message gives the highest matching entry number. Nothing is posted.', 'Read the entry with Data.Records.Get. Send the same request with repeatAfterEntryNo set to that number only when the time must be posted again.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::ConfirmationRequired, 'expectedCount was omitted.', 'Resend the same request with the returned line count.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::ConfirmationMismatch, 'expectedCount differs from the request line count.', 'Review the request and supply its exact line count.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::BusinessCentralError, 'Native posting rejected the date, setup or another posting condition. The entire request is rolled back.', 'Correct the condition named by Business Central and retry. No journal batch, journal lines or ledger entries from the request remain.'));
    end;

    /// <summary>Declares irreversible confirmed posting.</summary>
    internal procedure GetEffect(var Effect: JsonObject)
    begin
        Effect.Add('effect', 'irreversible');
        Effect.Add('idempotent', false);
        Effect.Add('irreversible', true);
        Effect.Add('requiresConfirmation', true);
        Effect.Add('permissionSet', 'BIFROST MfgPost ori');
        Effect.Add('changes', 'Posts native capacity ledger entries and related costing entries atomically; expectedCount counts request lines. Repeating a posted request is refused with PreconditionFailed and posts nothing; repeatAfterEntryNo allows one additional posting.');
    end;

    /// <summary>Links to capacity load and output posting.</summary>
    internal procedure GetRelated(var Related: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Related.Add(Contract.RelatedEntry('Data.Records.Get', 'Read centers and released order routing references.'));
        Related.Add(Contract.RelatedEntry('Manufacturing.CapacityLoad.Get', 'Read planned load against calendar capacity.'));
        Related.Add(Contract.RelatedEntry('Manufacturing.ProductionJournal.Post', 'Post production output and consumption with setup and run time.'));
    end;

    /// <summary>Explains confirmation and safe retries.</summary>
    internal procedure GetWorkflow(var Workflow: JsonObject)
    begin
        Workflow.Add('text', 'Read centers and released order operations. Prepare lines, review the confirmation count, then post once. When the outcome is uncertain, send the same request again: if it was posted, the answer is PreconditionFailed with the matching entry number. To post the same time again on purpose, add repeatAfterEntryNo with that number. If that request is also retried, it finds the new entry and is refused.');
    end;

    /// <summary>Provides a linked stop-time request.</summary>
    internal procedure GetExamples(var Examples: JsonArray)
    var
        Example: JsonObject;
        Request: JsonObject;
        Data: JsonObject;
        Line: JsonObject;
        Lines: JsonArray;
    begin
        Example.Add('title', 'Post linked stop time');
        Request.Add('type', 'Manufacturing.CapacityJournal.Post');
        Line.Add('type', 'workCenter');
        Line.Add('no', 'WC-01');
        Line.Add('postingDate', '2026-12-21');
        Line.Add('stopTime', 1);
        Line.Add('stopCode', 'BREAK');
        Line.Add('prodOrderNo', 'PROD-01');
        Line.Add('operationNo', '10');
        Lines.Add(Line);
        Data.Add('lines', Lines);
        Data.Add('expectedCount', 1);
        Request.Add('data', Data);
        Example.Add('request', Request);
        Examples.Add(Example);
    end;

    /// <summary>Returns an English overview in every language.</summary>
    internal procedure GetOverview(var Overview: Text)
    var
        OverviewLbl: Label 'Post capacity time through standard Business Central posting. This message type posts only lines linked to a Released production order and its operation at the selected center, stop-time-only lines included.', Locked = true;
    begin
        Overview := OverviewLbl;
    end;

    /// <summary>Explains atomicity and native posting restrictions.</summary>
    internal procedure GetNotes(var Notes: Text)
    var
        NotesLbl: Label 'The entire request is atomic. An invalid line or native posting failure leaves no ledger entries, journal lines or temporary batch. Times use the center capacity unit; scrap uses the item unit. This message type posts only lines linked to a Released production order, stop-time-only lines included. Posting never creates output quantities or bypasses native checks. A blocked parent work center also blocks machine-center posting. A genuine second posting with equal values is refused once and then needs repeatAfterEntryNo. Equal lines inside one request are all posted, because expectedCount confirms them.', Locked = true;
    begin
        Notes := NotesLbl;
    end;


}
