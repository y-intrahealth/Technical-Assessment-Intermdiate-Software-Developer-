unit webroutes;

{$mode objfpc}{$H+}

interface

procedure RegisterAllRoutes;

implementation

uses
  Classes, SysUtils, StrUtils, DateUtils, Math, fpjson, jsonparser, httpdefs, httproute,
  sqldb, db, datamod, refdata, generator, serializers;

const
  MAX_COHORT_SIZE = 5000;
  MAX_PAGE_SIZE = 200;

var
  StartTime: TDateTime;

{ --- helpers --- }

procedure SetCors(AResponse: TResponse);
begin
  AResponse.SetCustomHeader('Access-Control-Allow-Origin', '*');
  AResponse.SetCustomHeader('Access-Control-Allow-Methods', 'GET,POST,PATCH,DELETE,OPTIONS');
  AResponse.SetCustomHeader('Access-Control-Allow-Headers', 'Content-Type');
end;

procedure WriteJSONBody(AResponse: TResponse; AStatus: Integer; J: TJSONData);
begin
  AResponse.Code := AStatus;
  AResponse.ContentType := 'application/json; charset=utf-8';
  SetCors(AResponse);
  AResponse.Content := J.AsJSON;
  J.Free;
end;

procedure WriteError(AResponse: TResponse; AStatus: Integer; const AMsg: string);
var
  J: TJSONObject;
begin
  J := TJSONObject.Create;
  J.Add('error', AMsg);
  WriteJSONBody(AResponse, AStatus, J);
end;

function ParamInt(ARequest: TRequest; const AName: string; ADefault: Integer): Integer;
var
  S: string;
begin
  S := ARequest.QueryFields.Values[AName];
  if S = '' then Exit(ADefault);
  Result := StrToIntDef(S, ADefault);
end;

function ParamStr(ARequest: TRequest; const AName, ADefault: string): string;
begin
  Result := ARequest.QueryFields.Values[AName];
  if Result = '' then Result := ADefault;
end;

function ParseBody(ARequest: TRequest): TJSONData;
begin
  if Trim(ARequest.Content) = '' then
    Exit(TJSONObject.Create);
  Result := GetJSON(ARequest.Content);
end;

function CohortRowToJSON(Q: TSQLQuery): TJSONObject;
var
  CondData: TJSONData;
begin
  Result := TJSONObject.Create;
  Result.Add('id', Q.FieldByName('id').AsLargeInt);
  Result.Add('name', Q.FieldByName('name').AsString);
  Result.Add('size', Q.FieldByName('size').AsInteger);
  Result.Add('age_min', Q.FieldByName('age_min').AsInteger);
  Result.Add('age_max', Q.FieldByName('age_max').AsInteger);
  Result.Add('sex_ratio', Q.FieldByName('sex_ratio').AsFloat);
  CondData := GetJSON(Q.FieldByName('conditions').AsString);
  Result.Add('conditions', CondData);
  Result.Add('region', Q.FieldByName('region').AsString);
  Result.Add('seed', Q.FieldByName('seed').AsLargeInt);
  Result.Add('created_at', Q.FieldByName('created_at').AsString);
end;

function PatientRowToJSON(Q: TSQLQuery): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('syn_id', Q.FieldByName('syn_id').AsString);
  Result.Add('given_name', Q.FieldByName('given_name').AsString);
  Result.Add('family_name', Q.FieldByName('family_name').AsString);
  Result.Add('birth_date', Q.FieldByName('birth_date').AsString);
  Result.Add('sex', Q.FieldByName('sex').AsString);
  Result.Add('address_line', Q.FieldByName('address_line').AsString);
  Result.Add('city', Q.FieldByName('city').AsString);
  Result.Add('region', Q.FieldByName('region').AsString);
  Result.Add('postal_code', Q.FieldByName('postal_code').AsString);
end;

function FetchCohort(ACohortId: Int64): TSQLQuery;
begin
  Result := DM.NewQuery;
  Result.SQL.Text := 'SELECT * FROM cohorts WHERE id = :cid';
  Result.Params.ParamByName('cid').AsLargeInt := ACohortId;
  Result.Open;
end;

function FetchPatient(ACohortId: Int64; const ASynId: string): TSQLQuery;
begin
  Result := DM.NewQuery;
  Result.SQL.Text := 'SELECT * FROM patients WHERE cohort_id = :cid AND syn_id = :syn';
  Result.Params.ParamByName('cid').AsLargeInt := ACohortId;
  Result.Params.ParamByName('syn').AsString := ASynId;
  Result.Open;
end;

function RouteIdInt(ARequest: TRequest; const AName: string): Int64;
begin
  Result := StrToInt64Def(ARequest.RouteParams[AName], 0);
end;

procedure ValidateAndInsertCohort(Body: TJSONObject; out ACohortId: Int64;
  out AParams: TCohortParams; out AError: string);
var
  CondArr: TJSONArray;
  I: Integer;
  Q: TSQLQuery;
  CondCodes: TJSONArray;
  RegIdx: Integer;
  CondCode: string;
begin
  AError := '';
  AParams.Name := Body.Get('name', '');
  if Trim(AParams.Name) = '' then begin AError := 'name is required'; Exit; end;
  AParams.Size := Body.Get('size', 0);
  if (AParams.Size <= 0) or (AParams.Size > MAX_COHORT_SIZE) then
  begin
    AError := Format('size must be between 1 and %d', [MAX_COHORT_SIZE]); Exit;
  end;
  AParams.AgeMin := Body.Get('age_min', 0);
  AParams.AgeMax := Body.Get('age_max', 0);
  if (AParams.AgeMin < 0) or (AParams.AgeMax > 120) or (AParams.AgeMin >= AParams.AgeMax) then
  begin
    AError := 'invalid age range (0..120, age_min < age_max)'; Exit;
  end;
  AParams.SexRatio := Body.Get('sex_ratio', 0.5);
  if (AParams.SexRatio < 0) or (AParams.SexRatio > 1) then
  begin
    AError := 'sex_ratio must be between 0 and 1'; Exit;
  end;
  AParams.Region := Body.Get('region', '');
  RegIdx := FindRegion(AParams.Region);
  if RegIdx < 0 then
  begin
    AError := 'unknown region: ' + AParams.Region; Exit;
  end;

  CondCodes := TJSONArray.Create;
  if Body.Find('conditions', jtArray) <> nil then
  begin
    CondArr := Body.Arrays['conditions'];
    SetLength(AParams.Conditions, CondArr.Count);
    for I := 0 to CondArr.Count - 1 do
    begin
      CondCode := CondArr.Strings[I];
      if FindCondition(CondCode) < 0 then
      begin
        CondCodes.Free;
        AError := 'unknown condition: ' + CondCode;
        Exit;
      end;
      AParams.Conditions[I] := CondCode;
      CondCodes.Add(CondCode);
    end;
  end;

  AParams.Seed := Body.Get('seed', Int64(0));
  if AParams.Seed = 0 then
    AParams.Seed := DateTimeToUnix(Now) xor Random(MaxInt);

  Q := DM.NewQuery;
  try
    Q.SQL.Text :=
      'INSERT INTO cohorts (name, size, age_min, age_max, sex_ratio, conditions, region, seed) ' +
      'VALUES (:name, :size, :age_min, :age_max, :sex_ratio, :conditions, :region, :seed)';
    Q.Params.ParamByName('name').AsString := AParams.Name;
    Q.Params.ParamByName('size').AsInteger := AParams.Size;
    Q.Params.ParamByName('age_min').AsInteger := AParams.AgeMin;
    Q.Params.ParamByName('age_max').AsInteger := AParams.AgeMax;
    Q.Params.ParamByName('sex_ratio').AsFloat := AParams.SexRatio;
    Q.Params.ParamByName('conditions').AsString := CondCodes.AsJSON;
    Q.Params.ParamByName('region').AsString := AParams.Region;
    Q.Params.ParamByName('seed').AsLargeInt := AParams.Seed;
    Q.ExecSQL;
    ACohortId := DM.SQLiteConn.GetInsertID;
    DM.SQLTrans.Commit;
  finally
    Q.Free;
    CondCodes.Free;
  end;
end;

{ --- handlers --- }

procedure HandleOptions(ARequest: TRequest; AResponse: TResponse);
begin
  AResponse.Code := 204;
  SetCors(AResponse);
  AResponse.Content := '';
end;

procedure HandleCohortsCreate(ARequest: TRequest; AResponse: TResponse);
var
  Body: TJSONData;
  CohortId: Int64;
  Params: TCohortParams;
  Err: string;
  Gen: TGenerator;
  Q: TSQLQuery;
begin
  try
    Body := ParseBody(ARequest);
  except
    on E: Exception do
    begin
      WriteError(AResponse, 400, 'invalid JSON: ' + E.Message);
      Exit;
    end;
  end;
  try
    if not (Body is TJSONObject) then
    begin
      WriteError(AResponse, 400, 'body must be a JSON object');
      Exit;
    end;
    ValidateAndInsertCohort(TJSONObject(Body), CohortId, Params, Err);
    if Err <> '' then
    begin
      WriteError(AResponse, 400, Err);
      Exit;
    end;
  finally
    Body.Free;
  end;

  Gen := TGenerator.Create;
  try
    Gen.Generate(CohortId, Params);
  finally
    Gen.Free;
  end;

  Q := FetchCohort(CohortId);
  try
    WriteJSONBody(AResponse, 201, CohortRowToJSON(Q));
  finally
    Q.Free;
  end;
end;

procedure HandleCohortsList(ARequest: TRequest; AResponse: TResponse);
var
  Q: TSQLQuery;
  Arr: TJSONArray;
  Page, PageSize: Integer;
  Result: TJSONObject;
  TotalQ: TSQLQuery;
  Total: Integer;
begin
  Page := Max(0, ParamInt(ARequest, 'page', 0));
  PageSize := EnsureRange(ParamInt(ARequest, 'page_size', 50), 1, MAX_PAGE_SIZE);

  Arr := TJSONArray.Create;
  Q := DM.NewQuery;
  try
    Q.SQL.Text := 'SELECT * FROM cohorts ORDER BY id DESC LIMIT :lim OFFSET :off';
    Q.Params.ParamByName('lim').AsInteger := PageSize;
    Q.Params.ParamByName('off').AsInteger := Page * PageSize;
    Q.Open;
    while not Q.EOF do
    begin
      Arr.Add(CohortRowToJSON(Q));
      Q.Next;
    end;
  finally
    Q.Free;
  end;

  TotalQ := DM.NewQuery;
  try
    TotalQ.SQL.Text := 'SELECT COUNT(*) AS c FROM cohorts';
    TotalQ.Open;
    Total := TotalQ.FieldByName('c').AsInteger;
  finally
    TotalQ.Free;
  end;

  Result := TJSONObject.Create;
  Result.Add('cohorts', Arr);
  Result.Add('page', Page);
  Result.Add('page_size', PageSize);
  Result.Add('total', Total);
  WriteJSONBody(AResponse, 200, Result);
end;

function CohortSummary(ACohortId: Int64): TJSONObject;
var
  Q: TSQLQuery;
begin
  Result := TJSONObject.Create;
  Q := DM.NewQuery;
  try
    Q.SQL.Text :=
      'SELECT COUNT(*) AS total, ' +
      '       SUM(CASE WHEN sex=''M'' THEN 1 ELSE 0 END) AS m, ' +
      '       SUM(CASE WHEN sex=''F'' THEN 1 ELSE 0 END) AS f ' +
      'FROM patients WHERE cohort_id = :cid';
    Q.Params.ParamByName('cid').AsLargeInt := ACohortId;
    Q.Open;
    Result.Add('patient_count', Q.FieldByName('total').AsInteger);
    Result.Add('male_count', Q.FieldByName('m').AsInteger);
    Result.Add('female_count', Q.FieldByName('f').AsInteger);
  finally
    Q.Free;
  end;
end;

procedure HandleCohortGet(ARequest: TRequest; AResponse: TResponse);
var
  Q: TSQLQuery;
  Obj: TJSONObject;
  CohortId: Int64;
begin
  CohortId := RouteIdInt(ARequest, 'id');
  Q := FetchCohort(CohortId);
  try
    if Q.EOF then
    begin
      WriteError(AResponse, 404, 'cohort not found');
      Exit;
    end;
    Obj := CohortRowToJSON(Q);
    Obj.Add('summary', CohortSummary(CohortId));
    WriteJSONBody(AResponse, 200, Obj);
  finally
    Q.Free;
  end;
end;

procedure HandleCohortUpdate(ARequest: TRequest; AResponse: TResponse);
var
  Body: TJSONData;
  CohortId: Int64;
  NewName: string;
  Q, Q2: TSQLQuery;
begin
  CohortId := RouteIdInt(ARequest, 'id');
  try
    Body := ParseBody(ARequest);
  except
    on E: Exception do
    begin
      WriteError(AResponse, 400, 'invalid JSON: ' + E.Message);
      Exit;
    end;
  end;
  try
    if not (Body is TJSONObject) then
    begin
      WriteError(AResponse, 400, 'body must be JSON object');
      Exit;
    end;
    NewName := TJSONObject(Body).Get('name', '');
    if Trim(NewName) = '' then
    begin
      WriteError(AResponse, 400, 'name is required');
      Exit;
    end;
  finally
    Body.Free;
  end;

  Q := DM.NewQuery;
  try
    Q.SQL.Text := 'UPDATE cohorts SET name = :name WHERE id = :cid';
    Q.Params.ParamByName('name').AsString := NewName;
    Q.Params.ParamByName('cid').AsLargeInt := CohortId;
    Q.ExecSQL;
    DM.SQLTrans.Commit;
    if Q.RowsAffected = 0 then
    begin
      WriteError(AResponse, 404, 'cohort not found');
      Exit;
    end;
  finally
    Q.Free;
  end;

  Q2 := FetchCohort(CohortId);
  try
    WriteJSONBody(AResponse, 200, CohortRowToJSON(Q2));
  finally
    Q2.Free;
  end;
end;

procedure HandleCohortDelete(ARequest: TRequest; AResponse: TResponse);
const
  CASCADE_SQL: array[0..4] of string = (
    'DELETE FROM medications WHERE patient_id IN (SELECT id FROM patients WHERE cohort_id = :cid)',
    'DELETE FROM encounters WHERE patient_id IN (SELECT id FROM patients WHERE cohort_id = :cid)',
    'DELETE FROM observations WHERE patient_id IN (SELECT id FROM patients WHERE cohort_id = :cid)',
    'DELETE FROM patient_conditions WHERE patient_id IN (SELECT id FROM patients WHERE cohort_id = :cid)',
    'DELETE FROM patients WHERE cohort_id = :cid'
  );
var
  Q: TSQLQuery;
  CohortId: Int64;
  I: Integer;
begin
  CohortId := RouteIdInt(ARequest, 'id');
  Q := DM.NewQuery;
  try
    for I := 0 to High(CASCADE_SQL) do
    begin
      Q.SQL.Text := CASCADE_SQL[I];
      Q.Params.ParamByName('cid').AsLargeInt := CohortId;
      Q.ExecSQL;
    end;
    Q.SQL.Text := 'DELETE FROM cohorts WHERE id = :cid';
    Q.Params.ParamByName('cid').AsLargeInt := CohortId;
    Q.ExecSQL;
    DM.SQLTrans.Commit;
    if Q.RowsAffected = 0 then
    begin
      WriteError(AResponse, 404, 'cohort not found');
      Exit;
    end;
  finally
    Q.Free;
  end;
  AResponse.Code := 204;
  SetCors(AResponse);
  AResponse.Content := '';
end;

procedure LoadCohortParams(ACohortId: Int64; out AParams: TCohortParams; out AFound: Boolean);
var
  Q: TSQLQuery;
  CondData: TJSONData;
  CondArr: TJSONArray;
  I: Integer;
begin
  AFound := False;
  Q := FetchCohort(ACohortId);
  try
    if Q.EOF then Exit;
    AParams.Name := Q.FieldByName('name').AsString;
    AParams.Size := Q.FieldByName('size').AsInteger;
    AParams.AgeMin := Q.FieldByName('age_min').AsInteger;
    AParams.AgeMax := Q.FieldByName('age_max').AsInteger;
    AParams.SexRatio := Q.FieldByName('sex_ratio').AsFloat;
    AParams.Region := Q.FieldByName('region').AsString;
    AParams.Seed := Q.FieldByName('seed').AsLargeInt;
    CondData := GetJSON(Q.FieldByName('conditions').AsString);
    try
      if CondData is TJSONArray then
      begin
        CondArr := TJSONArray(CondData);
        SetLength(AParams.Conditions, CondArr.Count);
        for I := 0 to CondArr.Count - 1 do
          AParams.Conditions[I] := CondArr.Strings[I];
      end;
    finally
      CondData.Free;
    end;
    AFound := True;
  finally
    Q.Free;
  end;
end;

procedure HandleCohortRegenerate(ARequest: TRequest; AResponse: TResponse);
var
  CohortId: Int64;
  Params: TCohortParams;
  Found: Boolean;
  Body: TJSONData;
  NewSeed: Int64;
  Q: TSQLQuery;
  Gen: TGenerator;
  ResQ: TSQLQuery;
begin
  CohortId := RouteIdInt(ARequest, 'id');
  LoadCohortParams(CohortId, Params, Found);
  if not Found then
  begin
    WriteError(AResponse, 404, 'cohort not found');
    Exit;
  end;

  NewSeed := 0;
  try
    Body := ParseBody(ARequest);
    try
      if Body is TJSONObject then
        NewSeed := TJSONObject(Body).Get('seed', Int64(0));
    finally
      Body.Free;
    end;
  except
  end;
  if NewSeed = 0 then
    NewSeed := DateTimeToUnix(Now) xor Random(MaxInt);
  Params.Seed := NewSeed;

  DeletePatientsForCohort(CohortId);

  Q := DM.NewQuery;
  try
    Q.SQL.Text := 'UPDATE cohorts SET seed = :s WHERE id = :cid';
    Q.Params.ParamByName('s').AsLargeInt := NewSeed;
    Q.Params.ParamByName('cid').AsLargeInt := CohortId;
    Q.ExecSQL;
    DM.SQLTrans.Commit;
  finally
    Q.Free;
  end;

  Gen := TGenerator.Create;
  try
    Gen.Generate(CohortId, Params);
  finally
    Gen.Free;
  end;

  ResQ := FetchCohort(CohortId);
  try
    WriteJSONBody(AResponse, 200, CohortRowToJSON(ResQ));
  finally
    ResQ.Free;
  end;
end;

procedure HandleCohortClone(ARequest: TRequest; AResponse: TResponse);
var
  CohortId, NewId: Int64;
  Params: TCohortParams;
  Found: Boolean;
  Body: TJSONData;
  NewName: string;
  Q: TSQLQuery;
  Gen: TGenerator;
  CondArr: TJSONArray;
  I: Integer;
  ResQ: TSQLQuery;
begin
  CohortId := RouteIdInt(ARequest, 'id');
  LoadCohortParams(CohortId, Params, Found);
  if not Found then
  begin
    WriteError(AResponse, 404, 'cohort not found');
    Exit;
  end;

  NewName := Params.Name + ' (copy)';
  try
    Body := ParseBody(ARequest);
    try
      if Body is TJSONObject then
        NewName := TJSONObject(Body).Get('name', NewName);
    finally
      Body.Free;
    end;
  except
  end;

  Params.Name := NewName;
  Params.Seed := DateTimeToUnix(Now) xor Random(MaxInt);

  CondArr := TJSONArray.Create;
  for I := 0 to High(Params.Conditions) do
    CondArr.Add(Params.Conditions[I]);

  Q := DM.NewQuery;
  try
    Q.SQL.Text :=
      'INSERT INTO cohorts (name, size, age_min, age_max, sex_ratio, conditions, region, seed) ' +
      'VALUES (:name, :size, :age_min, :age_max, :sex_ratio, :conditions, :region, :seed)';
    Q.Params.ParamByName('name').AsString := Params.Name;
    Q.Params.ParamByName('size').AsInteger := Params.Size;
    Q.Params.ParamByName('age_min').AsInteger := Params.AgeMin;
    Q.Params.ParamByName('age_max').AsInteger := Params.AgeMax;
    Q.Params.ParamByName('sex_ratio').AsFloat := Params.SexRatio;
    Q.Params.ParamByName('conditions').AsString := CondArr.AsJSON;
    Q.Params.ParamByName('region').AsString := Params.Region;
    Q.Params.ParamByName('seed').AsLargeInt := Params.Seed;
    Q.ExecSQL;
    NewId := DM.SQLiteConn.GetInsertID;
    DM.SQLTrans.Commit;
  finally
    Q.Free;
    CondArr.Free;
  end;

  Gen := TGenerator.Create;
  try
    Gen.Generate(NewId, Params);
  finally
    Gen.Free;
  end;

  ResQ := FetchCohort(NewId);
  try
    WriteJSONBody(AResponse, 201, CohortRowToJSON(ResQ));
  finally
    ResQ.Free;
  end;
end;

procedure HandlePatientsList(ARequest: TRequest; AResponse: TResponse);
var
  CohortId: Int64;
  Page, PageSize: Integer;
  Q, TotalQ: TSQLQuery;
  Arr: TJSONArray;
  Filter, FilterClause, ParamsSearch: string;
  Total: Integer;
  Result: TJSONObject;
begin
  CohortId := RouteIdInt(ARequest, 'id');
  Page := Max(0, ParamInt(ARequest, 'page', 0));
  PageSize := EnsureRange(ParamInt(ARequest, 'page_size', 25), 1, MAX_PAGE_SIZE);
  Filter := ParamStr(ARequest, 'sex', '');

  FilterClause := '';
  if (Filter = 'M') or (Filter = 'F') then
    FilterClause := ' AND sex = :sex';

  ParamsSearch := ParamStr(ARequest, 'q', '');
  if ParamsSearch <> '' then
    FilterClause := FilterClause + ' AND (given_name LIKE :q OR family_name LIKE :q OR syn_id LIKE :q)';

  Arr := TJSONArray.Create;
  Q := DM.NewQuery;
  try
    Q.SQL.Text := 'SELECT * FROM patients WHERE cohort_id = :cid' + FilterClause +
                  ' ORDER BY id LIMIT :lim OFFSET :off';
    Q.Params.ParamByName('cid').AsLargeInt := CohortId;
    if (Filter = 'M') or (Filter = 'F') then
      Q.Params.ParamByName('sex').AsString := Filter;
    if ParamsSearch <> '' then
      Q.Params.ParamByName('q').AsString := '%' + ParamsSearch + '%';
    Q.Params.ParamByName('lim').AsInteger := PageSize;
    Q.Params.ParamByName('off').AsInteger := Page * PageSize;
    Q.Open;
    while not Q.EOF do
    begin
      Arr.Add(PatientRowToJSON(Q));
      Q.Next;
    end;
  finally
    Q.Free;
  end;

  TotalQ := DM.NewQuery;
  try
    TotalQ.SQL.Text := 'SELECT COUNT(*) AS c FROM patients WHERE cohort_id = :cid' + FilterClause;
    TotalQ.Params.ParamByName('cid').AsLargeInt := CohortId;
    if (Filter = 'M') or (Filter = 'F') then
      TotalQ.Params.ParamByName('sex').AsString := Filter;
    if ParamsSearch <> '' then
      TotalQ.Params.ParamByName('q').AsString := '%' + ParamsSearch + '%';
    TotalQ.Open;
    Total := TotalQ.FieldByName('c').AsInteger;
  finally
    TotalQ.Free;
  end;

  Result := TJSONObject.Create;
  Result.Add('patients', Arr);
  Result.Add('page', Page);
  Result.Add('page_size', PageSize);
  Result.Add('total', Total);
  WriteJSONBody(AResponse, 200, Result);
end;

procedure HandlePatientGet(ARequest: TRequest; AResponse: TResponse);
var
  CohortId: Int64;
  SynId: string;
  Q, QC: TSQLQuery;
  Obj: TJSONObject;
  CondArr: TJSONArray;
  CondObj: TJSONObject;
  PatientId: Int64;
begin
  CohortId := RouteIdInt(ARequest, 'id');
  SynId := ARequest.RouteParams['syn_id'];
  Q := FetchPatient(CohortId, SynId);
  try
    if Q.EOF then
    begin
      WriteError(AResponse, 404, 'patient not found in cohort');
      Exit;
    end;
    Obj := PatientRowToJSON(Q);
    PatientId := Q.FieldByName('id').AsLargeInt;

    CondArr := TJSONArray.Create;
    QC := DM.NewQuery;
    try
      QC.SQL.Text := 'SELECT condition_code, condition_display, onset_date FROM patient_conditions WHERE patient_id = :pid';
      QC.Params.ParamByName('pid').AsLargeInt := PatientId;
      QC.Open;
      while not QC.EOF do
      begin
        CondObj := TJSONObject.Create;
        CondObj.Add('code', QC.FieldByName('condition_code').AsString);
        CondObj.Add('display', QC.FieldByName('condition_display').AsString);
        CondObj.Add('onset_date', QC.FieldByName('onset_date').AsString);
        CondArr.Add(CondObj);
        QC.Next;
      end;
    finally
      QC.Free;
    end;
    Obj.Add('conditions', CondArr);
    WriteJSONBody(AResponse, 200, Obj);
  finally
    Q.Free;
  end;
end;

procedure ListPatientChildren(ARequest: TRequest; AResponse: TResponse;
  const ASQL: string; const AKey: string);
var
  CohortId: Int64;
  SynId: string;
  PatQ, ChildQ: TSQLQuery;
  Arr: TJSONArray;
  Obj: TJSONObject;
  PatientId: Int64;
  Result: TJSONObject;
  I: Integer;
begin
  CohortId := RouteIdInt(ARequest, 'id');
  SynId := ARequest.RouteParams['syn_id'];
  PatQ := FetchPatient(CohortId, SynId);
  try
    if PatQ.EOF then
    begin
      WriteError(AResponse, 404, 'patient not found in cohort');
      Exit;
    end;
    PatientId := PatQ.FieldByName('id').AsLargeInt;
  finally
    PatQ.Free;
  end;

  Arr := TJSONArray.Create;
  ChildQ := DM.NewQuery;
  try
    ChildQ.SQL.Text := ASQL;
    ChildQ.Params.ParamByName('pid').AsLargeInt := PatientId;
    ChildQ.Open;
    while not ChildQ.EOF do
    begin
      Obj := TJSONObject.Create;
      for I := 0 to ChildQ.FieldCount - 1 do
      begin
        if ChildQ.Fields[I].DataType = ftFloat then
          Obj.Add(ChildQ.Fields[I].FieldName, ChildQ.Fields[I].AsFloat)
        else if ChildQ.Fields[I].DataType in [ftInteger, ftLargeInt, ftSmallint] then
          Obj.Add(ChildQ.Fields[I].FieldName, ChildQ.Fields[I].AsLargeInt)
        else
          Obj.Add(ChildQ.Fields[I].FieldName, ChildQ.Fields[I].AsString);
      end;
      Arr.Add(Obj);
      ChildQ.Next;
    end;
  finally
    ChildQ.Free;
  end;

  Result := TJSONObject.Create;
  Result.Add(AKey, Arr);
  WriteJSONBody(AResponse, 200, Result);
end;

procedure HandlePatientObservations(ARequest: TRequest; AResponse: TResponse);
begin
  ListPatientChildren(ARequest, AResponse,
    'SELECT code, display, value, unit, observed_at FROM observations WHERE patient_id = :pid ORDER BY observed_at',
    'observations');
end;

procedure HandlePatientEncounters(ARequest: TRequest; AResponse: TResponse);
begin
  ListPatientChildren(ARequest, AResponse,
    'SELECT encounter_type, reason, start_date, end_date FROM encounters WHERE patient_id = :pid ORDER BY start_date',
    'encounters');
end;

procedure HandlePatientMedications(ARequest: TRequest; AResponse: TResponse);
begin
  ListPatientChildren(ARequest, AResponse,
    'SELECT code, display, dosage, start_date, end_date FROM medications WHERE patient_id = :pid ORDER BY start_date',
    'medications');
end;

procedure HandleStats(ARequest: TRequest; AResponse: TResponse);
var
  CohortId: Int64;
  Q, QC: TSQLQuery;
  Obj: TJSONObject;
  ObsCountQ, EncCountQ, MedCountQ: TSQLQuery;
begin
  CohortId := RouteIdInt(ARequest, 'id');
  Q := FetchCohort(CohortId);
  try
    if Q.EOF then
    begin
      WriteError(AResponse, 404, 'cohort not found');
      Exit;
    end;
  finally
    Q.Free;
  end;

  Obj := CohortSummary(CohortId);

  QC := DM.NewQuery;
  try
    QC.SQL.Text :=
      'SELECT AVG(CAST((julianday(''now'') - julianday(birth_date))/365.25 AS REAL)) AS mean_age, ' +
      'MIN(birth_date) AS oldest_birth, MAX(birth_date) AS youngest_birth ' +
      'FROM patients WHERE cohort_id = :cid';
    QC.Params.ParamByName('cid').AsLargeInt := CohortId;
    QC.Open;
    if not QC.EOF then
    begin
      Obj.Add('mean_age', QC.FieldByName('mean_age').AsFloat);
      Obj.Add('oldest_birth_date', QC.FieldByName('oldest_birth').AsString);
      Obj.Add('youngest_birth_date', QC.FieldByName('youngest_birth').AsString);
    end;
  finally
    QC.Free;
  end;

  ObsCountQ := DM.NewQuery;
  try
    ObsCountQ.SQL.Text :=
      'SELECT COUNT(*) AS c FROM observations o JOIN patients p ON o.patient_id = p.id WHERE p.cohort_id = :cid';
    ObsCountQ.Params.ParamByName('cid').AsLargeInt := CohortId;
    ObsCountQ.Open;
    Obj.Add('observation_count', ObsCountQ.FieldByName('c').AsInteger);
  finally
    ObsCountQ.Free;
  end;

  EncCountQ := DM.NewQuery;
  try
    EncCountQ.SQL.Text :=
      'SELECT COUNT(*) AS c FROM encounters e JOIN patients p ON e.patient_id = p.id WHERE p.cohort_id = :cid';
    EncCountQ.Params.ParamByName('cid').AsLargeInt := CohortId;
    EncCountQ.Open;
    Obj.Add('encounter_count', EncCountQ.FieldByName('c').AsInteger);
  finally
    EncCountQ.Free;
  end;

  MedCountQ := DM.NewQuery;
  try
    MedCountQ.SQL.Text :=
      'SELECT COUNT(*) AS c FROM medications m JOIN patients p ON m.patient_id = p.id WHERE p.cohort_id = :cid';
    MedCountQ.Params.ParamByName('cid').AsLargeInt := CohortId;
    MedCountQ.Open;
    Obj.Add('medication_count', MedCountQ.FieldByName('c').AsInteger);
  finally
    MedCountQ.Free;
  end;

  WriteJSONBody(AResponse, 200, Obj);
end;

procedure HandleStatsAgeDistribution(ARequest: TRequest; AResponse: TResponse);
var
  CohortId: Int64;
  Q: TSQLQuery;
  Arr: TJSONArray;
  Bucket: TJSONObject;
  Result: TJSONObject;
begin
  CohortId := RouteIdInt(ARequest, 'id');
  Q := DM.NewQuery;
  try
    Q.SQL.Text :=
      'WITH ages AS (' +
      '  SELECT CAST((julianday(''now'') - julianday(birth_date)) / 365.25 AS INTEGER) AS age ' +
      '  FROM patients WHERE cohort_id = :cid' +
      ') ' +
      'SELECT (age/10)*10 AS bucket_start, COUNT(*) AS c ' +
      'FROM ages GROUP BY bucket_start ORDER BY bucket_start';
    Q.Params.ParamByName('cid').AsLargeInt := CohortId;
    Q.Open;
    Arr := TJSONArray.Create;
    while not Q.EOF do
    begin
      Bucket := TJSONObject.Create;
      Bucket.Add('bucket_start', Q.FieldByName('bucket_start').AsInteger);
      Bucket.Add('bucket_end', Q.FieldByName('bucket_start').AsInteger + 9);
      Bucket.Add('count', Q.FieldByName('c').AsInteger);
      Arr.Add(Bucket);
      Q.Next;
    end;
  finally
    Q.Free;
  end;
  Result := TJSONObject.Create;
  Result.Add('buckets', Arr);
  WriteJSONBody(AResponse, 200, Result);
end;

procedure HandleStatsConditionPrevalence(ARequest: TRequest; AResponse: TResponse);
var
  CohortId: Int64;
  Q, SizeQ: TSQLQuery;
  Arr: TJSONArray;
  Row: TJSONObject;
  CohortSize, Count: Integer;
  Result: TJSONObject;
begin
  CohortId := RouteIdInt(ARequest, 'id');

  SizeQ := DM.NewQuery;
  try
    SizeQ.SQL.Text := 'SELECT COUNT(*) AS c FROM patients WHERE cohort_id = :cid';
    SizeQ.Params.ParamByName('cid').AsLargeInt := CohortId;
    SizeQ.Open;
    CohortSize := SizeQ.FieldByName('c').AsInteger;
  finally
    SizeQ.Free;
  end;

  Arr := TJSONArray.Create;
  Q := DM.NewQuery;
  try
    Q.SQL.Text :=
      'SELECT pc.condition_code, pc.condition_display, COUNT(*) AS c ' +
      'FROM patient_conditions pc JOIN patients p ON pc.patient_id = p.id ' +
      'WHERE p.cohort_id = :cid ' +
      'GROUP BY pc.condition_code, pc.condition_display ' +
      'ORDER BY c DESC';
    Q.Params.ParamByName('cid').AsLargeInt := CohortId;
    Q.Open;
    while not Q.EOF do
    begin
      Count := Q.FieldByName('c').AsInteger;
      Row := TJSONObject.Create;
      Row.Add('code', Q.FieldByName('condition_code').AsString);
      Row.Add('display', Q.FieldByName('condition_display').AsString);
      Row.Add('count', Count);
      if CohortSize > 0 then
        Row.Add('prevalence', Count / CohortSize)
      else
        Row.Add('prevalence', 0.0);
      Arr.Add(Row);
      Q.Next;
    end;
  finally
    Q.Free;
  end;

  Result := TJSONObject.Create;
  Result.Add('cohort_size', CohortSize);
  Result.Add('conditions', Arr);
  WriteJSONBody(AResponse, 200, Result);
end;

procedure HandleCohortExport(ARequest: TRequest; AResponse: TResponse);
var
  CohortId: Int64;
  Q: TSQLQuery;
  Fmt: string;
  Bundle: TJSONObject;
  Mem: TMemoryStream;
begin
  CohortId := RouteIdInt(ARequest, 'id');
  Q := FetchCohort(CohortId);
  try
    if Q.EOF then
    begin
      WriteError(AResponse, 404, 'cohort not found');
      Exit;
    end;
  finally
    Q.Free;
  end;

  Fmt := LowerCase(ParamStr(ARequest, 'format', 'fhir-bundle'));
  SetCors(AResponse);

  if Fmt = 'fhir-bundle' then
  begin
    Bundle := BuildCohortBundle(CohortId);
    try
      AResponse.Code := 200;
      AResponse.ContentType := 'application/fhir+json; charset=utf-8';
      AResponse.SetCustomHeader('Content-Disposition',
        Format('attachment; filename="cohort_%d_bundle.json"', [CohortId]));
      AResponse.Content := Bundle.AsJSON;
    finally
      Bundle.Free;
    end;
  end
  else if Fmt = 'ndjson' then
  begin
    Mem := TMemoryStream.Create;
    try
      WriteCohortNDJSON(CohortId, Mem);
      Mem.Position := 0;
      AResponse.Code := 200;
      AResponse.ContentType := 'application/x-ndjson; charset=utf-8';
      AResponse.SetCustomHeader('Content-Disposition',
        Format('attachment; filename="cohort_%d.ndjson"', [CohortId]));
      AResponse.ContentStream := Mem;
      AResponse.SendContent;
      AResponse.ContentStream := nil;
    finally
      Mem.Free;
    end;
  end
  else if Fmt = 'csv' then
  begin
    Mem := TMemoryStream.Create;
    try
      WriteCohortCSV(CohortId, Mem);
      Mem.Position := 0;
      AResponse.Code := 200;
      AResponse.ContentType := 'text/csv; charset=utf-8';
      AResponse.SetCustomHeader('Content-Disposition',
        Format('attachment; filename="cohort_%d.csv"', [CohortId]));
      AResponse.ContentStream := Mem;
      AResponse.SendContent;
      AResponse.ContentStream := nil;
    finally
      Mem.Free;
    end;
  end
  else
    WriteError(AResponse, 400, 'unknown format: ' + Fmt);
end;

procedure HandlePatientExport(ARequest: TRequest; AResponse: TResponse);
var
  CohortId, PatientId: Int64;
  SynId: string;
  Q: TSQLQuery;
  Bundle: TJSONObject;
begin
  CohortId := RouteIdInt(ARequest, 'id');
  SynId := ARequest.RouteParams['syn_id'];
  Q := FetchPatient(CohortId, SynId);
  try
    if Q.EOF then
    begin
      WriteError(AResponse, 404, 'patient not found in cohort');
      Exit;
    end;
    PatientId := Q.FieldByName('id').AsLargeInt;
  finally
    Q.Free;
  end;
  Bundle := BuildPatientBundle(PatientId, SynId);
  try
    AResponse.Code := 200;
    AResponse.ContentType := 'application/fhir+json; charset=utf-8';
    SetCors(AResponse);
    AResponse.SetCustomHeader('Content-Disposition',
      Format('attachment; filename="patient_%s_bundle.json"', [SynId]));
    AResponse.Content := Bundle.AsJSON;
  finally
    Bundle.Free;
  end;
end;

procedure HandleConditions(ARequest: TRequest; AResponse: TResponse);
var
  Arr: TJSONArray;
  Obj, ObsObj, MedObj: TJSONObject;
  ObsArr, MedArr: TJSONArray;
  I, J: Integer;
  Result: TJSONObject;
begin
  Arr := TJSONArray.Create;
  for I := 0 to High(Conditions) do
  begin
    Obj := TJSONObject.Create;
    Obj.Add('code', Conditions[I].Code);
    Obj.Add('display', Conditions[I].Display);
    Obj.Add('category', Conditions[I].Category);
    Obj.Add('prevalence', Conditions[I].Prevalence);
    Obj.Add('onset_age_min', Conditions[I].OnsetAgeMin);
    Obj.Add('onset_age_max', Conditions[I].OnsetAgeMax);

    ObsArr := TJSONArray.Create;
    for J := 0 to High(Conditions[I].Observations) do
    begin
      ObsObj := TJSONObject.Create;
      ObsObj.Add('code', Conditions[I].Observations[J].Code);
      ObsObj.Add('display', Conditions[I].Observations[J].Display);
      ObsObj.Add('unit', Conditions[I].Observations[J].UnitCode);
      ObsObj.Add('min', Conditions[I].Observations[J].MinValue);
      ObsObj.Add('max', Conditions[I].Observations[J].MaxValue);
      ObsArr.Add(ObsObj);
    end;
    Obj.Add('observations', ObsArr);

    MedArr := TJSONArray.Create;
    for J := 0 to High(Conditions[I].Medications) do
    begin
      MedObj := TJSONObject.Create;
      MedObj.Add('code', Conditions[I].Medications[J].Code);
      MedObj.Add('display', Conditions[I].Medications[J].Display);
      MedObj.Add('dosage', Conditions[I].Medications[J].Dosage);
      MedArr.Add(MedObj);
    end;
    Obj.Add('medications', MedArr);

    Arr.Add(Obj);
  end;
  Result := TJSONObject.Create;
  Result.Add('conditions', Arr);
  WriteJSONBody(AResponse, 200, Result);
end;

procedure HandleRegions(ARequest: TRequest; AResponse: TResponse);
var
  Arr: TJSONArray;
  Obj: TJSONObject;
  I: Integer;
  Result: TJSONObject;
begin
  Arr := TJSONArray.Create;
  for I := 0 to High(Regions) do
  begin
    Obj := TJSONObject.Create;
    Obj.Add('code', Regions[I].Code);
    Obj.Add('name', Regions[I].Name);
    Obj.Add('country', Regions[I].Country);
    Obj.Add('city_count', Length(Regions[I].Cities));
    Obj.Add('given_names_m', Length(Regions[I].GivenNamesM));
    Obj.Add('given_names_f', Length(Regions[I].GivenNamesF));
    Obj.Add('family_names', Length(Regions[I].FamilyNames));
    Arr.Add(Obj);
  end;
  Result := TJSONObject.Create;
  Result.Add('regions', Arr);
  WriteJSONBody(AResponse, 200, Result);
end;

procedure HandleHealth(ARequest: TRequest; AResponse: TResponse);
var
  Obj: TJSONObject;
  Q: TSQLQuery;
begin
  Obj := TJSONObject.Create;
  Obj.Add('status', 'ok');
  Obj.Add('service', 'synthcohort');
  Obj.Add('version', '1.0.0');
  Obj.Add('uptime_seconds', SecondsBetween(Now, StartTime));
  Q := DM.NewQuery;
  try
    Q.SQL.Text :=
      'SELECT (SELECT COUNT(*) FROM cohorts) AS cohorts, ' +
      '       (SELECT COUNT(*) FROM patients) AS patients';
    Q.Open;
    Obj.Add('cohort_count', Q.FieldByName('cohorts').AsInteger);
    Obj.Add('patient_count', Q.FieldByName('patients').AsInteger);
  finally
    Q.Free;
  end;
  Obj.Add('phi_policy', 'synthetic-only');
  WriteJSONBody(AResponse, 200, Obj);
end;

{ --- route registration --- }

procedure RegisterAllRoutes;
begin
  StartTime := Now;

  HTTPRouter.RegisterRoute('/api/cohorts', rmPost, @HandleCohortsCreate);
  HTTPRouter.RegisterRoute('/api/cohorts', rmGet, @HandleCohortsList);
  HTTPRouter.RegisterRoute('/api/cohorts/:id', rmGet, @HandleCohortGet);
  HTTPRouter.RegisterRoute('/api/cohorts/:id', rmPut, @HandleCohortUpdate);
  HTTPRouter.RegisterRoute('/api/cohorts/:id', rmDelete, @HandleCohortDelete);

  HTTPRouter.RegisterRoute('/api/cohorts/:id/regenerate', rmPost, @HandleCohortRegenerate);
  HTTPRouter.RegisterRoute('/api/cohorts/:id/clone', rmPost, @HandleCohortClone);

  HTTPRouter.RegisterRoute('/api/cohorts/:id/patients', rmGet, @HandlePatientsList);
  HTTPRouter.RegisterRoute('/api/cohorts/:id/patients/:syn_id', rmGet, @HandlePatientGet);
  HTTPRouter.RegisterRoute('/api/cohorts/:id/patients/:syn_id/observations', rmGet, @HandlePatientObservations);
  HTTPRouter.RegisterRoute('/api/cohorts/:id/patients/:syn_id/encounters', rmGet, @HandlePatientEncounters);
  HTTPRouter.RegisterRoute('/api/cohorts/:id/patients/:syn_id/medications', rmGet, @HandlePatientMedications);

  HTTPRouter.RegisterRoute('/api/cohorts/:id/stats', rmGet, @HandleStats);
  HTTPRouter.RegisterRoute('/api/cohorts/:id/stats/age-distribution', rmGet, @HandleStatsAgeDistribution);
  HTTPRouter.RegisterRoute('/api/cohorts/:id/stats/condition-prevalence', rmGet, @HandleStatsConditionPrevalence);

  HTTPRouter.RegisterRoute('/api/cohorts/:id/export', rmGet, @HandleCohortExport);
  HTTPRouter.RegisterRoute('/api/cohorts/:id/patients/:syn_id/export', rmGet, @HandlePatientExport);

  HTTPRouter.RegisterRoute('/api/conditions', rmGet, @HandleConditions);
  HTTPRouter.RegisterRoute('/api/regions', rmGet, @HandleRegions);
  HTTPRouter.RegisterRoute('/api/health', rmGet, @HandleHealth);

  HTTPRouter.RegisterRoute('/*', rmOptions, @HandleOptions);
end;

end.
