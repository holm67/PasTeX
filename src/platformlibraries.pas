unit PlatformLibraries;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Dynlibs;
function LoadOptionalLibrary(const Names:array of string):TLibHandle;
procedure ReleaseUnusedNativeMemory;
procedure RestoreGraphicsEnvironment;
implementation
uses SysUtils;
procedure ReleaseUnusedNativeMemory;
{$IFDEF LINUX}
type TTrim=function(Padding:SizeUInt):Integer; cdecl;
var LibraryHandle:TLibHandle; Trim:TTrim;
{$ENDIF}
begin
  {$IFDEF LINUX}
  { Qt/Pango use libc's heap independently of FPC. Return their unused
    font and drawing allocations after a document has settled. }
  LibraryHandle:=LoadLibrary('libc.so.6');
  if LibraryHandle=NilHandle then Exit;
  try Pointer(Trim):=GetProcedureAddress(LibraryHandle,'malloc_trim'); if Assigned(Trim) then Trim(0);
  finally UnloadLibrary(LibraryHandle); end;
  {$ENDIF}
end;
function LoadOptionalLibrary(const Names:array of string):TLibHandle;
var Name:string;
begin
  Result:=NilHandle;
  for Name in Names do begin
    { Prefer explicitly shipped libraries beside the executable. }
    Result:=LoadLibrary(ExtractFilePath(ParamStr(0))+Name);
    if Result=NilHandle then Result:=LoadLibrary(Name);
    if Result<>NilHandle then Exit;
  end;
end;
{$IF DEFINED(LINUX) AND (DEFINED(LCLqt5) OR DEFINED(LCLgtk3))}
const
  {$IFDEF LCLqt5}
  Backend='QT_QPA_PLATFORM'; XBackend='xcb';
  Option='QT_XCB_GL_INTEGRATION'; Raster='none';
  {$ELSE}
  Backend='GDK_BACKEND'; XBackend='x11';
  Option='GDK_GL'; Raster='disable';
  {$ENDIF}
function Env(Key:PChar):PChar; cdecl; external 'c' name 'getenv';
function SetEnv(Key,Value:PChar; Replace:LongInt):LongInt; cdecl; external 'c' name 'setenv';
function UnsetEnv(Key:PChar):LongInt; cdecl; external 'c' name 'unsetenv';
var AddedOption:Boolean;

procedure RestoreGraphicsEnvironment;
begin
  if AddedOption then begin UnsetEnv(Option); AddedOption:=False; end;
end;

initialization
  { The editor uses raster painting. Skip loading X11 GL drivers during
    widget creation and restore the environment for external tools. }
  if (Env('DISPLAY')<>nil) and (Env('WAYLAND_DISPLAY')=nil) and (Env('WAYLAND_SOCKET')=nil)
    and ((Env(Backend)=nil) or (string(Env(Backend))=XBackend)) and (Env(Option)=nil) then
    AddedOption:=SetEnv(Option,Raster,0)=0;
{$ELSE}
procedure RestoreGraphicsEnvironment;
begin end;
{$ENDIF}
end.
