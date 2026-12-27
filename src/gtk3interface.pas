unit Gtk3Interface;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses {$IF DEFINED(UNIX) AND NOT DEFINED(DisableCWString)}cwstring,{$ENDIF}InterfaceBase;
implementation
uses Gtk3Int, Forms, Classes, SysUtils, LCLType, Clipbrd, LazGtk3, LazGdk3, LazGLib2;

{ GDK atoms are opaque pointers. Passing an empty object by value loses the
  MIME name on some LCL versions. Use the same targets for both selections. }
type
  PRequest=^TClipboardRequestEvent;
  TEditorWidgets=class(TGtk3WidgetSet)
  private
    FRequests:array[TClipboardType] of TClipboardRequestEvent;
  public
    function ClipboardFormatNeedsNullByte(const AFormat:TPredefinedClipboardFormat):Boolean; override;
    function ClipboardFormatToMimeType(FormatID:TClipboardFormat):string; override;
    function ClipboardGetData(ClipboardType:TClipboardType; FormatID:TClipboardFormat; Stream:TStream):Boolean; override;
    function ClipboardGetFormats(ClipboardType:TClipboardType; var Count:Integer; var List:PClipboardFormat):Boolean; override;
    function ClipboardGetOwnerShip(ClipboardType:TClipboardType; OnRequestProc:TClipboardRequestEvent;
      FormatCount:Integer; Formats:PClipboardFormat):Boolean; override;
  end;

function AtomName(Atom:PGdkAtom):PChar; cdecl; external LazGdk3_library name 'gdk_atom_name';
function Selection(Kind:TClipboardType):PGtkClipboard;
const Names:array[TClipboardType] of PChar=('PRIMARY','SECONDARY','CLIPBOARD');
begin Result:=gtk_clipboard_get(TGdkAtom.intern(Names[Kind],False)); end;

function TEditorWidgets.ClipboardFormatNeedsNullByte(const AFormat:TPredefinedClipboardFormat):Boolean;
begin Result:=False; end;

function TEditorWidgets.ClipboardFormatToMimeType(FormatID:TClipboardFormat):string;
var Name:PChar;
begin
  if FormatID=0 then Exit('');
  Name:=AtomName(PGdkAtom(FormatID));
  try Result:=StrPas(Name); finally g_free(Name); end;
end;

function TEditorWidgets.ClipboardGetFormats(ClipboardType:TClipboardType; var Count:Integer; var List:PClipboardFormat):Boolean;
var Atoms:PGdkAtom; I:Integer;
begin
  Count:=0; List:=nil; Atoms:=nil;
  Result:=gtk_clipboard_wait_for_targets(Selection(ClipboardType),@Atoms,@Count);
  if not Result then Exit;
  try
    if (Atoms=nil) or (Count<=0) then begin Count:=0; Exit; end;
    GetMem(List,(Count+1)*SizeOf(TClipboardFormat));
    Move(Atoms^,List^,Count*SizeOf(TClipboardFormat));
    { SynEdit checks for plain text even when a client advertises just UTF8_STRING. }
    if not gtk_targets_include_text(Atoms,Count) then Exit;
    for I:=0 to Count-1 do if List[I]=CF_TEXT then Exit;
    List[Count]:=CF_TEXT; Inc(Count);
  finally g_free(Atoms); end;
end;

function TEditorWidgets.ClipboardGetData(ClipboardType:TClipboardType; FormatID:TClipboardFormat; Stream:TStream):Boolean;
var Clip:PGtkClipboard; Data:PGtkSelectionData; Text:PChar; Size:gint;
begin
  Clip:=Selection(ClipboardType);
  if FormatID=CF_TEXT then begin
    Data:=gtk_clipboard_wait_for_contents(Clip,TGdkAtom.intern('text/plain;charset=utf-8',False));
    if Data=nil then Data:=gtk_clipboard_wait_for_contents(Clip,TGdkAtom.intern('text/plain;charset=UTF-8',False));
    if Data=nil then begin
      Text:=gtk_clipboard_wait_for_text(Clip); if Text=nil then Exit(False);
      try Stream.WriteBuffer(Text^,StrLen(Text)); finally g_free(Text); end;
      Exit(True);
    end;
  end else Data:=gtk_clipboard_wait_for_contents(Clip,PGdkAtom(FormatID));
  if Data=nil then Exit(False);
  try
    Size:=gtk_selection_data_get_length(Data); Result:=Size>=0;
    if Size>0 then Stream.WriteBuffer(gtk_selection_data_get_data(Data)^,Size);
  finally gtk_selection_data_free(Data); end;
end;

procedure Supply(Clip:PGtkClipboard; Data:PGtkSelectionData; Info:guint; Context:gpointer); cdecl;
var Request:TClipboardRequestEvent; Stream:TMemoryStream; Target:PGdkAtom; Format:TClipboardFormat;
begin
  Request:=PRequest(Context)^; if not Assigned(Request) then Exit;
  Target:=gtk_selection_data_get_target(Data);
  if Info=0 then Format:=CF_TEXT else Format:=TClipboardFormat(Target);
  Stream:=TMemoryStream.Create;
  try
    Request(Format,Stream);
    if (Info=0) and (Target<>PGdkAtom(Format)) then begin
      if Stream.Size>0 then gtk_selection_data_set_text(Data,Stream.Memory,Stream.Size)
      else gtk_selection_data_set_text(Data,'',0);
    end else gtk_selection_data_set(Data,Target,8,Stream.Memory,Stream.Size);
  finally Stream.Free; end;
end;

procedure ReleaseSelection(Clip:PGtkClipboard; Context:gpointer); cdecl;
var Request:TClipboardRequestEvent;
begin
  Request:=PRequest(Context)^; PRequest(Context)^:=nil;
  if Assigned(Request) then Request(0,nil);
end;

function TEditorWidgets.ClipboardGetOwnerShip(ClipboardType:TClipboardType; OnRequestProc:TClipboardRequestEvent;
  FormatCount:Integer; Formats:PClipboardFormat):Boolean;
var Clip:PGtkClipboard; Targets:PGtkTargetList; Entries:PGtkTargetEntry; Count,I:Integer; Slot:PRequest;
begin
  Clip:=Selection(ClipboardType);
  if (Formats=nil) or (FormatCount=0) then begin gtk_clipboard_clear(Clip); Exit(False); end;
  Targets:=gtk_target_list_new(nil,0);
  try
    for I:=0 to FormatCount-1 do
      if Formats[I]=CF_TEXT then gtk_target_list_add_text_targets(Targets,0)
      else gtk_target_list_add(Targets,PGdkAtom(Formats[I]),0,1);
    Entries:=gtk_target_table_new_from_list(Targets,@Count);
  finally gtk_target_list_unref(Targets); end;
  try
    { Replacing our own targets synchronously releases the previous offer. }
    Slot:=@FRequests[ClipboardType]; Slot^:=nil;
    Result:=gtk_clipboard_set_with_data(Clip,Entries,Count,@Supply,@ReleaseSelection,Slot);
    if Result then begin
      Slot^:=OnRequestProc;
      if ClipboardType=ctClipboard then gtk_clipboard_set_can_store(Clip,nil,0);
    end;
  finally gtk_target_table_free(Entries,Count); end;
end;

initialization
  CreateWidgetSet(TEditorWidgets);
finalization
  FreeWidgetSet;
end.
