program PasTeX;
{ SPDX-License-Identifier: GPL-3.0-or-later }

{$mode objfpc}{$H+}
{$IFDEF MSWINDOWS}{$APPTYPE GUI}{$ENDIF}

uses
  {$IFDEF LINUX}cmem,{$ENDIF}
  {$IFDEF UNIX}cthreads,{$ENDIF}
  TeXFileSearch, PlatformLibraries, {$IFDEF LCLgtk3}Gtk3Interface{$ELSE}Interfaces{$ENDIF}, Forms, {$IFDEF LCLqt6}Qt6,{$ENDIF} MainForm;

{$R *.res}

begin
  RequireDerivedFormResource := True;
  Application.Scaled:=True;
  Application.Title:='PasTeX';
  Application.Initialize;
  Application.CreateForm(TMainForm, MainWindow);
  RestoreGraphicsEnvironment;
  Application.Run;
  {$IFDEF LCLqt6}
  { Drain queued tab deletions while Qt's palette is still available. }
  Application.MainForm.Free;
  QCoreApplication_sendPostedEvents(nil,QEventDeferredDelete);
  {$ENDIF}
end.
