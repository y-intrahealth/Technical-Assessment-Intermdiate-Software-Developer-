program synthcohort;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Classes, SysUtils, fphttpapp,
  datamod, refdata, generator, serializers, webroutes;

begin
  Randomize;
  Application.Title := 'SynthCohort';
  Application.Port := StrToIntDef(GetEnvironmentVariable('PORT'), 8080);
  Application.Threaded := False;

  DM := TSynthDataModule.Create(nil);
  try
    DM.Connect;
    DM.InitSchema;

    RegisterAllRoutes;

    Writeln('SynthCohort listening on :', Application.Port);
    Application.Initialize;
    Application.Run;
  finally
    DM.Free;
  end;
end.
