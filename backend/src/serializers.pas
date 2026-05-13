unit serializers;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, sqldb;

const
  SYNTH_SYSTEM = 'http://example.org/synthetic';
  ICD10_SYSTEM = 'http://hl7.org/fhir/sid/icd-10';
  LOINC_SYSTEM = 'http://loinc.org';
  UCUM_SYSTEM = 'http://unitsofmeasure.org';
  RXNORM_SYSTEM = 'http://www.nlm.nih.gov/research/umls/rxnorm';
  ACTCODE_SYSTEM = 'http://terminology.hl7.org/CodeSystem/v3-ActCode';

function SyntheticMetaTag: TJSONObject;
function PatientToFHIR(AQ: TSQLQuery): TJSONObject;
function ConditionToFHIR(AQ: TSQLQuery; const APatientSynId: string): TJSONObject;
function ObservationToFHIR(AQ: TSQLQuery; const APatientSynId: string): TJSONObject;
function EncounterToFHIR(AQ: TSQLQuery; const APatientSynId: string): TJSONObject;
function MedicationToFHIR(AQ: TSQLQuery; const APatientSynId: string): TJSONObject;

function BuildPatientBundle(APatientId: Int64; const APatientSynId: string): TJSONObject;
function BuildCohortBundle(ACohortId: Int64): TJSONObject;

procedure WriteCohortNDJSON(ACohortId: Int64; AStream: TStream);
procedure WriteCohortCSV(ACohortId: Int64; AStream: TStream);

implementation

uses
  datamod;

function SyntheticMetaTag: TJSONObject;
var
  Arr: TJSONArray;
  Tag: TJSONObject;
begin
  Result := TJSONObject.Create;
  Arr := TJSONArray.Create;
  Tag := TJSONObject.Create;
  Tag.Add('system', SYNTH_SYSTEM);
  Tag.Add('code', 'synthetic');
  Tag.Add('display', 'Synthetic data');
  Arr.Add(Tag);
  Result.Add('tag', Arr);
end;

function Coding(const ASystem, ACode, ADisplay: string): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('system', ASystem);
  Result.Add('code', ACode);
  Result.Add('display', ADisplay);
end;

function CodeableConcept(const ASystem, ACode, ADisplay: string): TJSONObject;
var
  Arr: TJSONArray;
begin
  Result := TJSONObject.Create;
  Arr := TJSONArray.Create;
  Arr.Add(Coding(ASystem, ACode, ADisplay));
  Result.Add('coding', Arr);
end;

function PatientToFHIR(AQ: TSQLQuery): TJSONObject;
var
  Names, Givens, Addresses, Lines: TJSONArray;
  Name, Addr: TJSONObject;
  Sex: string;
begin
  Result := TJSONObject.Create;
  Result.Add('resourceType', 'Patient');
  Result.Add('id', AQ.FieldByName('syn_id').AsString);
  Result.Add('meta', SyntheticMetaTag);

  Names := TJSONArray.Create;
  Name := TJSONObject.Create;
  Name.Add('family', AQ.FieldByName('family_name').AsString);
  Givens := TJSONArray.Create;
  Givens.Add(AQ.FieldByName('given_name').AsString);
  Name.Add('given', Givens);
  Names.Add(Name);
  Result.Add('name', Names);

  Sex := AQ.FieldByName('sex').AsString;
  if Sex = 'M' then
    Result.Add('gender', 'male')
  else if Sex = 'F' then
    Result.Add('gender', 'female')
  else
    Result.Add('gender', 'unknown');

  Result.Add('birthDate', AQ.FieldByName('birth_date').AsString);

  Addresses := TJSONArray.Create;
  Addr := TJSONObject.Create;
  Lines := TJSONArray.Create;
  Lines.Add(AQ.FieldByName('address_line').AsString);
  Addr.Add('line', Lines);
  Addr.Add('city', AQ.FieldByName('city').AsString);
  Addr.Add('state', AQ.FieldByName('region').AsString);
  Addr.Add('postalCode', AQ.FieldByName('postal_code').AsString);
  Addresses.Add(Addr);
  Result.Add('address', Addresses);
end;

function ConditionToFHIR(AQ: TSQLQuery; const APatientSynId: string): TJSONObject;
var
  Subj: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('resourceType', 'Condition');
  Result.Add('meta', SyntheticMetaTag);
  Result.Add('code', CodeableConcept(ICD10_SYSTEM,
    AQ.FieldByName('condition_code').AsString,
    AQ.FieldByName('condition_display').AsString));
  Subj := TJSONObject.Create;
  Subj.Add('reference', 'Patient/' + APatientSynId);
  Result.Add('subject', Subj);
  Result.Add('onsetDateTime', AQ.FieldByName('onset_date').AsString);
end;

function ObservationToFHIR(AQ: TSQLQuery; const APatientSynId: string): TJSONObject;
var
  Subj, ValQty: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('resourceType', 'Observation');
  Result.Add('meta', SyntheticMetaTag);
  Result.Add('status', 'final');
  Result.Add('code', CodeableConcept(LOINC_SYSTEM,
    AQ.FieldByName('code').AsString,
    AQ.FieldByName('display').AsString));
  Subj := TJSONObject.Create;
  Subj.Add('reference', 'Patient/' + APatientSynId);
  Result.Add('subject', Subj);
  Result.Add('effectiveDateTime', AQ.FieldByName('observed_at').AsString);

  ValQty := TJSONObject.Create;
  ValQty.Add('value', AQ.FieldByName('value').AsFloat);
  ValQty.Add('unit', AQ.FieldByName('unit').AsString);
  ValQty.Add('system', UCUM_SYSTEM);
  ValQty.Add('code', AQ.FieldByName('unit').AsString);
  Result.Add('valueQuantity', ValQty);
end;

function EncounterClass(const AType: string): TJSONObject;
var
  Code: string;
begin
  if AType = 'inpatient' then Code := 'IMP'
  else if AType = 'emergency' then Code := 'EMER'
  else if AType = 'wellness' then Code := 'AMB'
  else Code := 'AMB';
  Result := TJSONObject.Create;
  Result.Add('system', ACTCODE_SYSTEM);
  Result.Add('code', Code);
end;

function EncounterToFHIR(AQ: TSQLQuery; const APatientSynId: string): TJSONObject;
var
  Subj, Period: TJSONObject;
  Reasons: TJSONArray;
  ReasonObj: TJSONObject;
  EndDate: string;
begin
  Result := TJSONObject.Create;
  Result.Add('resourceType', 'Encounter');
  Result.Add('meta', SyntheticMetaTag);
  Result.Add('status', 'finished');
  Result.Add('class', EncounterClass(AQ.FieldByName('encounter_type').AsString));
  Subj := TJSONObject.Create;
  Subj.Add('reference', 'Patient/' + APatientSynId);
  Result.Add('subject', Subj);

  Period := TJSONObject.Create;
  Period.Add('start', AQ.FieldByName('start_date').AsString);
  EndDate := AQ.FieldByName('end_date').AsString;
  if EndDate <> '' then
    Period.Add('end', EndDate);
  Result.Add('period', Period);

  if AQ.FieldByName('reason').AsString <> '' then
  begin
    Reasons := TJSONArray.Create;
    ReasonObj := TJSONObject.Create;
    ReasonObj.Add('text', AQ.FieldByName('reason').AsString);
    Reasons.Add(ReasonObj);
    Result.Add('reasonCode', Reasons);
  end;
end;

function MedicationToFHIR(AQ: TSQLQuery; const APatientSynId: string): TJSONObject;
var
  Subj: TJSONObject;
  Dosages: TJSONArray;
  Dose: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('resourceType', 'MedicationRequest');
  Result.Add('meta', SyntheticMetaTag);
  Result.Add('status', 'active');
  Result.Add('intent', 'order');
  Result.Add('medicationCodeableConcept', CodeableConcept(RXNORM_SYSTEM,
    AQ.FieldByName('code').AsString,
    AQ.FieldByName('display').AsString));
  Subj := TJSONObject.Create;
  Subj.Add('reference', 'Patient/' + APatientSynId);
  Result.Add('subject', Subj);
  Result.Add('authoredOn', AQ.FieldByName('start_date').AsString);

  Dosages := TJSONArray.Create;
  Dose := TJSONObject.Create;
  Dose.Add('text', AQ.FieldByName('dosage').AsString);
  Dosages.Add(Dose);
  Result.Add('dosageInstruction', Dosages);
end;

procedure AppendEntry(Arr: TJSONArray; AResource: TJSONObject);
var
  Entry: TJSONObject;
begin
  Entry := TJSONObject.Create;
  Entry.Add('resource', AResource);
  Arr.Add(Entry);
end;

function BuildPatientBundle(APatientId: Int64; const APatientSynId: string): TJSONObject;
var
  Entries: TJSONArray;
  Q: TSQLQuery;
begin
  Result := TJSONObject.Create;
  Result.Add('resourceType', 'Bundle');
  Result.Add('type', 'collection');
  Entries := TJSONArray.Create;

  Q := DM.NewQuery;
  try
    Q.SQL.Text := 'SELECT * FROM patients WHERE id = :pid';
    Q.Params.ParamByName('pid').AsLargeInt := APatientId;
    Q.Open;
    if not Q.EOF then
      AppendEntry(Entries, PatientToFHIR(Q));
    Q.Close;

    Q.SQL.Text := 'SELECT * FROM patient_conditions WHERE patient_id = :pid ORDER BY onset_date';
    Q.Params.ParamByName('pid').AsLargeInt := APatientId;
    Q.Open;
    while not Q.EOF do
    begin
      AppendEntry(Entries, ConditionToFHIR(Q, APatientSynId));
      Q.Next;
    end;
    Q.Close;

    Q.SQL.Text := 'SELECT * FROM observations WHERE patient_id = :pid ORDER BY observed_at';
    Q.Params.ParamByName('pid').AsLargeInt := APatientId;
    Q.Open;
    while not Q.EOF do
    begin
      AppendEntry(Entries, ObservationToFHIR(Q, APatientSynId));
      Q.Next;
    end;
    Q.Close;

    Q.SQL.Text := 'SELECT * FROM encounters WHERE patient_id = :pid ORDER BY start_date';
    Q.Params.ParamByName('pid').AsLargeInt := APatientId;
    Q.Open;
    while not Q.EOF do
    begin
      AppendEntry(Entries, EncounterToFHIR(Q, APatientSynId));
      Q.Next;
    end;
    Q.Close;

    Q.SQL.Text := 'SELECT * FROM medications WHERE patient_id = :pid ORDER BY start_date';
    Q.Params.ParamByName('pid').AsLargeInt := APatientId;
    Q.Open;
    while not Q.EOF do
    begin
      AppendEntry(Entries, MedicationToFHIR(Q, APatientSynId));
      Q.Next;
    end;
    Q.Close;
  finally
    Q.Free;
  end;

  Result.Add('entry', Entries);
end;

function BuildCohortBundle(ACohortId: Int64): TJSONObject;
var
  Entries: TJSONArray;
  QPat: TSQLQuery;
  PatId: Int64;
  SynId: string;
  PatBundle: TJSONObject;
  PatEntries: TJSONArray;
  I: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('resourceType', 'Bundle');
  Result.Add('type', 'collection');
  Entries := TJSONArray.Create;

  QPat := DM.NewQuery;
  try
    QPat.SQL.Text := 'SELECT id, syn_id FROM patients WHERE cohort_id = :cid ORDER BY id';
    QPat.Params.ParamByName('cid').AsLargeInt := ACohortId;
    QPat.Open;
    while not QPat.EOF do
    begin
      PatId := QPat.FieldByName('id').AsLargeInt;
      SynId := QPat.FieldByName('syn_id').AsString;
      PatBundle := BuildPatientBundle(PatId, SynId);
      try
        PatEntries := PatBundle.Arrays['entry'];
        for I := 0 to PatEntries.Count - 1 do
          Entries.Add(PatEntries.Items[I].Clone);
      finally
        PatBundle.Free;
      end;
      QPat.Next;
    end;
  finally
    QPat.Free;
  end;

  Result.Add('entry', Entries);
end;

procedure WriteString(AStream: TStream; const S: string);
var
  Bytes: TBytes;
begin
  if S = '' then Exit;
  Bytes := TEncoding.UTF8.GetBytes(S);
  AStream.WriteBuffer(Bytes[0], Length(Bytes));
end;

procedure WriteCohortNDJSON(ACohortId: Int64; AStream: TStream);
var
  QPat: TSQLQuery;
  PatId: Int64;
  SynId: string;
  PatBundle: TJSONObject;
  Entries: TJSONArray;
  Resource: TJSONData;
  I: Integer;
begin
  QPat := DM.NewQuery;
  try
    QPat.SQL.Text := 'SELECT id, syn_id FROM patients WHERE cohort_id = :cid ORDER BY id';
    QPat.Params.ParamByName('cid').AsLargeInt := ACohortId;
    QPat.Open;
    while not QPat.EOF do
    begin
      PatId := QPat.FieldByName('id').AsLargeInt;
      SynId := QPat.FieldByName('syn_id').AsString;
      PatBundle := BuildPatientBundle(PatId, SynId);
      try
        Entries := PatBundle.Arrays['entry'];
        for I := 0 to Entries.Count - 1 do
        begin
          Resource := TJSONObject(Entries.Items[I]).Find('resource');
          if Resource <> nil then
          begin
            WriteString(AStream, Resource.AsJSON);
            WriteString(AStream, LineEnding);
          end;
        end;
      finally
        PatBundle.Free;
      end;
      QPat.Next;
    end;
  finally
    QPat.Free;
  end;
end;

function CSVEscape(const S: string): string;
begin
  if (Pos(',', S) > 0) or (Pos('"', S) > 0) or (Pos(#10, S) > 0) then
    Result := '"' + StringReplace(S, '"', '""', [rfReplaceAll]) + '"'
  else
    Result := S;
end;

procedure WriteCohortCSV(ACohortId: Int64; AStream: TStream);
var
  Q: TSQLQuery;
  Conds, ConditionList: string;
begin
  WriteString(AStream, 'syn_id,given_name,family_name,sex,birth_date,city,region,postal_code,conditions' + LineEnding);

  Q := DM.NewQuery;
  try
    Q.SQL.Text :=
      'SELECT p.syn_id, p.given_name, p.family_name, p.sex, p.birth_date, ' +
      '  p.city, p.region, p.postal_code, ' +
      '  COALESCE((SELECT GROUP_CONCAT(condition_code, ''|'') ' +
      '            FROM patient_conditions WHERE patient_id = p.id), '''') AS conds ' +
      'FROM patients p WHERE p.cohort_id = :cid ORDER BY p.id';
    Q.Params.ParamByName('cid').AsLargeInt := ACohortId;
    Q.Open;
    while not Q.EOF do
    begin
      Conds := Q.FieldByName('conds').AsString;
      ConditionList :=
        CSVEscape(Q.FieldByName('syn_id').AsString) + ',' +
        CSVEscape(Q.FieldByName('given_name').AsString) + ',' +
        CSVEscape(Q.FieldByName('family_name').AsString) + ',' +
        CSVEscape(Q.FieldByName('sex').AsString) + ',' +
        CSVEscape(Q.FieldByName('birth_date').AsString) + ',' +
        CSVEscape(Q.FieldByName('city').AsString) + ',' +
        CSVEscape(Q.FieldByName('region').AsString) + ',' +
        CSVEscape(Q.FieldByName('postal_code').AsString) + ',' +
        CSVEscape(Conds);
      WriteString(AStream, ConditionList + LineEnding);
      Q.Next;
    end;
  finally
    Q.Free;
  end;
end;

end.
