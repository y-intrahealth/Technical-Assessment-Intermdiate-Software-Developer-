unit generator;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, sqldb, refdata;

type
  TCohortParams = record
    Name: string;
    Size: Integer;
    AgeMin: Integer;
    AgeMax: Integer;
    SexRatio: Double;
    Conditions: array of string;
    Region: string;
    Seed: Int64;
  end;

  TGenerator = class
  private
    FRand: Int64;
    FQPatient, FQCondition, FQObs, FQEnc, FQMed: TSQLQuery;
    procedure SeedRng(ASeed: Int64);
    function NextRand: Int64;
    function NextDouble: Double;
    function NextRange(AMin, AMax: Integer): Integer;
    function NextDoubleRange(AMin, AMax: Double): Double;
    function PickStr(const A: array of string): string;
    function MakeSynId: string;
    function PostalFromFormat(const AFmt: string): string;
    function FormatDate(D: TDateTime): string;
    procedure PrepareQueries;
    procedure InsertPatient(ACohortId: Int64; const ASynId, AGiven, AFamily, ABirth, ASex,
      AAddress, ACity, ARegion, APostal: string; out APatientId: Int64);
    procedure InsertCondition(APatientId: Int64; const ACode, ADisplay, AOnset: string);
    procedure InsertObservation(APatientId: Int64; const ACode, ADisplay: string;
      AValue: Double; const AUnit, AObservedAt: string);
    procedure InsertEncounter(APatientId: Int64; const AType, AReason, AStart, AEnd: string);
    procedure InsertMedication(APatientId: Int64; const ACode, ADisplay, ADosage, AStart, AEnd: string);
    procedure GenerateForCondition(APatientId: Int64; const ACondCode: string; AAge: Integer);
    procedure GenerateBaseline(APatientId: Int64);
    procedure GenerateEncounters(APatientId: Int64);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Generate(ACohortId: Int64; const AParams: TCohortParams);
  end;

procedure DeletePatientsForCohort(ACohortId: Int64);

implementation

uses
  Math, DateUtils, datamod;

procedure DeletePatientsForCohort(ACohortId: Int64);
var
  Q: TSQLQuery;
begin
  Q := DM.NewQuery;
  try
    Q.SQL.Text := 'DELETE FROM patients WHERE cohort_id = :cid';
    Q.Params.ParamByName('cid').AsLargeInt := ACohortId;
    Q.ExecSQL;
    DM.SQLTrans.Commit;
  finally
    Q.Free;
  end;
end;

constructor TGenerator.Create;
begin
  inherited Create;
  PrepareQueries;
end;

destructor TGenerator.Destroy;
begin
  FQPatient.Free;
  FQCondition.Free;
  FQObs.Free;
  FQEnc.Free;
  FQMed.Free;
  inherited;
end;

procedure TGenerator.PrepareQueries;
begin
  FQPatient := DM.NewQuery;
  FQPatient.SQL.Text :=
    'INSERT INTO patients (cohort_id, syn_id, given_name, family_name, birth_date, sex, ' +
    'address_line, city, region, postal_code) VALUES ' +
    '(:cid, :syn, :given, :family, :birth, :sex, :addr, :city, :region, :postal)';

  FQCondition := DM.NewQuery;
  FQCondition.SQL.Text :=
    'INSERT INTO patient_conditions (patient_id, condition_code, condition_display, onset_date) ' +
    'VALUES (:pid, :code, :display, :onset)';

  FQObs := DM.NewQuery;
  FQObs.SQL.Text :=
    'INSERT INTO observations (patient_id, code, display, value, unit, observed_at) ' +
    'VALUES (:pid, :code, :display, :value, :unit, :observed_at)';

  FQEnc := DM.NewQuery;
  FQEnc.SQL.Text :=
    'INSERT INTO encounters (patient_id, encounter_type, reason, start_date, end_date) ' +
    'VALUES (:pid, :type, :reason, :start, :end)';

  FQMed := DM.NewQuery;
  FQMed.SQL.Text :=
    'INSERT INTO medications (patient_id, code, display, dosage, start_date, end_date) ' +
    'VALUES (:pid, :code, :display, :dosage, :start, :end)';
end;

procedure TGenerator.SeedRng(ASeed: Int64);
begin
  FRand := ASeed;
  if FRand = 0 then FRand := 1;
end;

function TGenerator.NextRand: Int64;
begin
  FRand := FRand xor (FRand shl 13);
  FRand := FRand xor (FRand shr 7);
  FRand := FRand xor (FRand shl 17);
  Result := FRand;
end;

function TGenerator.NextDouble: Double;
var
  R: QWord;
begin
  R := QWord(NextRand) and QWord($7FFFFFFFFFFFFFFF);
  Result := R / High(Int64);
end;

function TGenerator.NextRange(AMin, AMax: Integer): Integer;
var
  R: QWord;
begin
  if AMax <= AMin then Exit(AMin);
  R := QWord(NextRand) and QWord($7FFFFFFFFFFFFFFF);
  Result := AMin + Integer(R mod QWord(AMax - AMin + 1));
end;

function TGenerator.NextDoubleRange(AMin, AMax: Double): Double;
begin
  Result := AMin + NextDouble * (AMax - AMin);
end;

function TGenerator.PickStr(const A: array of string): string;
begin
  if Length(A) = 0 then Exit('');
  Result := A[NextRange(0, High(A))];
end;

function TGenerator.MakeSynId: string;
const
  ALPHA: array[0..35] of Char =
    ('0','1','2','3','4','5','6','7','8','9',
     'A','B','C','D','E','F','G','H','I','J',
     'K','L','M','N','O','P','Q','R','S','T',
     'U','V','W','X','Y','Z');
var
  I: Integer;
begin
  Result := 'SYN-';
  for I := 1 to 8 do
    Result := Result + ALPHA[NextRange(0, 35)];
end;

function TGenerator.PostalFromFormat(const AFmt: string): string;
const
  DIGITS: array[0..9] of Char = ('0','1','2','3','4','5','6','7','8','9');
  LETTERS: array[0..25] of Char =
    ('A','B','C','D','E','F','G','H','I','J','K','L','M',
     'N','O','P','Q','R','S','T','U','V','W','X','Y','Z');
var
  I: Integer;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(AFmt) do
  begin
    C := AFmt[I];
    case C of
      '#': Result := Result + DIGITS[NextRange(0, 9)];
      'A': Result := Result + LETTERS[NextRange(0, 25)];
    else
      Result := Result + C;
    end;
  end;
end;

function TGenerator.FormatDate(D: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd', D);
end;

procedure TGenerator.InsertPatient(ACohortId: Int64;
  const ASynId, AGiven, AFamily, ABirth, ASex, AAddress, ACity, ARegion, APostal: string;
  out APatientId: Int64);
begin
  FQPatient.Params.ParamByName('cid').AsLargeInt := ACohortId;
  FQPatient.Params.ParamByName('syn').AsString := ASynId;
  FQPatient.Params.ParamByName('given').AsString := AGiven;
  FQPatient.Params.ParamByName('family').AsString := AFamily;
  FQPatient.Params.ParamByName('birth').AsString := ABirth;
  FQPatient.Params.ParamByName('sex').AsString := ASex;
  FQPatient.Params.ParamByName('addr').AsString := AAddress;
  FQPatient.Params.ParamByName('city').AsString := ACity;
  FQPatient.Params.ParamByName('region').AsString := ARegion;
  FQPatient.Params.ParamByName('postal').AsString := APostal;
  FQPatient.ExecSQL;
  APatientId := DM.SQLiteConn.GetInsertID;
end;

procedure TGenerator.InsertCondition(APatientId: Int64; const ACode, ADisplay, AOnset: string);
begin
  FQCondition.Params.ParamByName('pid').AsLargeInt := APatientId;
  FQCondition.Params.ParamByName('code').AsString := ACode;
  FQCondition.Params.ParamByName('display').AsString := ADisplay;
  FQCondition.Params.ParamByName('onset').AsString := AOnset;
  FQCondition.ExecSQL;
end;

procedure TGenerator.InsertObservation(APatientId: Int64; const ACode, ADisplay: string;
  AValue: Double; const AUnit, AObservedAt: string);
begin
  FQObs.Params.ParamByName('pid').AsLargeInt := APatientId;
  FQObs.Params.ParamByName('code').AsString := ACode;
  FQObs.Params.ParamByName('display').AsString := ADisplay;
  FQObs.Params.ParamByName('value').AsFloat := AValue;
  FQObs.Params.ParamByName('unit').AsString := AUnit;
  FQObs.Params.ParamByName('observed_at').AsString := AObservedAt;
  FQObs.ExecSQL;
end;

procedure TGenerator.InsertEncounter(APatientId: Int64; const AType, AReason, AStart, AEnd: string);
begin
  FQEnc.Params.ParamByName('pid').AsLargeInt := APatientId;
  FQEnc.Params.ParamByName('type').AsString := AType;
  FQEnc.Params.ParamByName('reason').AsString := AReason;
  FQEnc.Params.ParamByName('start').AsString := AStart;
  FQEnc.Params.ParamByName('end').AsString := AEnd;
  FQEnc.ExecSQL;
end;

procedure TGenerator.InsertMedication(APatientId: Int64;
  const ACode, ADisplay, ADosage, AStart, AEnd: string);
begin
  FQMed.Params.ParamByName('pid').AsLargeInt := APatientId;
  FQMed.Params.ParamByName('code').AsString := ACode;
  FQMed.Params.ParamByName('display').AsString := ADisplay;
  FQMed.Params.ParamByName('dosage').AsString := ADosage;
  FQMed.Params.ParamByName('start').AsString := AStart;
  FQMed.Params.ParamByName('end').AsString := AEnd;
  FQMed.ExecSQL;
end;

procedure TGenerator.GenerateForCondition(APatientId: Int64; const ACondCode: string; AAge: Integer);
var
  Idx, J, K, ObsCount: Integer;
  Cond: TConditionTemplate;
  AdjPrev: Double;
  OnsetAgeAtDx: Integer;
  OnsetDate: TDateTime;
  ObsDate: TDateTime;
  Val: Double;
  StartDate: TDateTime;
begin
  Idx := FindCondition(ACondCode);
  if Idx < 0 then Exit;
  Cond := Conditions[Idx];

  AdjPrev := Cond.Prevalence;
  if AAge >= Cond.OnsetAgeMin then
    AdjPrev := AdjPrev * 1.6
  else
    AdjPrev := AdjPrev * 0.3;
  if AAge > Cond.OnsetAgeMax then
    AdjPrev := AdjPrev * 0.9;

  if NextDouble > AdjPrev then Exit;

  OnsetAgeAtDx := Cond.OnsetAgeMin + NextRange(0, Max(0, Min(AAge, Cond.OnsetAgeMax) - Cond.OnsetAgeMin));
  OnsetDate := IncYear(Now, -(AAge - OnsetAgeAtDx));
  InsertCondition(APatientId, Cond.Code, Cond.Display, FormatDate(OnsetDate));

  for J := 0 to High(Cond.Observations) do
  begin
    ObsCount := NextRange(2, 5);
    for K := 1 to ObsCount do
    begin
      ObsDate := IncDay(Now, -NextRange(0, 540));
      Val := NextDoubleRange(Cond.Observations[J].MinValue, Cond.Observations[J].MaxValue);
      InsertObservation(APatientId, Cond.Observations[J].Code, Cond.Observations[J].Display,
        Val, Cond.Observations[J].UnitCode, FormatDate(ObsDate));
    end;
  end;

  for J := 0 to High(Cond.Medications) do
  begin
    StartDate := IncDay(OnsetDate, NextRange(0, 90));
    InsertMedication(APatientId, Cond.Medications[J].Code, Cond.Medications[J].Display,
      Cond.Medications[J].Dosage, FormatDate(StartDate), '');
  end;
end;

procedure TGenerator.GenerateBaseline(APatientId: Int64);
var
  J, K, ObsCount: Integer;
  Val: Double;
  ObsDate: TDateTime;
begin
  for J := 0 to High(BaselineObs) do
  begin
    ObsCount := NextRange(1, 3);
    for K := 1 to ObsCount do
    begin
      ObsDate := IncDay(Now, -NextRange(0, 365));
      Val := NextDoubleRange(BaselineObs[J].MinValue, BaselineObs[J].MaxValue);
      InsertObservation(APatientId, BaselineObs[J].Code, BaselineObs[J].Display,
        Val, BaselineObs[J].UnitCode, FormatDate(ObsDate));
    end;
  end;
end;

procedure TGenerator.GenerateEncounters(APatientId: Int64);
const
  TYPES: array[0..3] of string = ('ambulatory', 'wellness', 'emergency', 'inpatient');
  REASONS: array[0..5] of string =
    ('Annual check-up', 'Follow-up', 'Medication review', 'Acute illness',
     'Lab review', 'Specialist consultation');
var
  Count, J: Integer;
  StartDate, EndDate: TDateTime;
  Days: Integer;
  EncType: string;
begin
  Count := NextRange(2, 6);
  for J := 1 to Count do
  begin
    Days := NextRange(0, 540);
    StartDate := IncDay(Now, -Days);
    EncType := TYPES[NextRange(0, 3)];
    if EncType = 'inpatient' then
      EndDate := IncDay(StartDate, NextRange(1, 7))
    else
      EndDate := StartDate;
    InsertEncounter(APatientId, EncType, REASONS[NextRange(0, 5)],
      FormatDate(StartDate), FormatDate(EndDate));
  end;
end;

procedure TGenerator.Generate(ACohortId: Int64; const AParams: TCohortParams);
var
  RegIdx, I, J: Integer;
  Reg: TRegion;
  Sex, GivenName, FamilyName, Address, City, Postal: string;
  Age: Integer;
  BirthDate: TDateTime;
  PatientId: Int64;
  SynId: string;
begin
  SeedRng(AParams.Seed);
  RegIdx := FindRegion(AParams.Region);
  if RegIdx < 0 then RegIdx := 0;
  Reg := Regions[RegIdx];

  for I := 1 to AParams.Size do
  begin
    if NextDouble < AParams.SexRatio then Sex := 'M' else Sex := 'F';
    Age := NextRange(AParams.AgeMin, AParams.AgeMax);
    BirthDate := IncDay(IncYear(Now, -Age), -NextRange(0, 364));

    if Sex = 'M' then
      GivenName := PickStr(Reg.GivenNamesM)
    else
      GivenName := PickStr(Reg.GivenNamesF);
    FamilyName := PickStr(Reg.FamilyNames);

    City := PickStr(Reg.Cities);
    Address := IntToStr(NextRange(1, 9999)) + ' ' + PickStr(Reg.FamilyNames) + ' Street';
    Postal := PostalFromFormat(Reg.PostalFormat);
    SynId := MakeSynId;

    InsertPatient(ACohortId, SynId, GivenName, FamilyName,
      FormatDate(BirthDate), Sex, Address, City, Reg.Code, Postal, PatientId);

    for J := 0 to High(AParams.Conditions) do
      GenerateForCondition(PatientId, AParams.Conditions[J], Age);

    GenerateBaseline(PatientId);
    GenerateEncounters(PatientId);
  end;

  DM.SQLTrans.Commit;
end;

end.
