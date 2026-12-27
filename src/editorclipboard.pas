unit EditorClipboard;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, LCLType, Clipbrd{$IFNDEF LCLgtk3}, Types, SynEdit, SynEditTypes{$ENDIF};
function ReadClipboardText:string;
function HasClipboardText:Boolean;
procedure WriteClipboardText(const Value:string);
function ReadBodyClipboard:string;
function HasVisualClipboard:Boolean;
procedure WriteVisualClipboard(const Source,Body:string);
{$IFNDEF LCLgtk3}procedure ConfigureClipboard(Editor:TSynEdit);{$ENDIF}
implementation
uses SysUtils
  {$IFDEF LCLqt5}, Qt5{$ENDIF}{$IFDEF LCLqt6}, Qt6{$ENDIF};
const BodyFormat='application/x-pastex-body';
function HasClipboardText:Boolean;
begin Result:=Clipboard.HasFormat(CF_TEXT); end;
procedure WriteClipboardText(const Value:string);
begin Clipboard.AsText:=Value; end;
procedure CleanClipboardText(var Value:string);
begin
  { A null terminates SynEdit's wrap scan before the end of the buffer. }
  if Pos(#0,Value)>0 then Value:=StringReplace(Value,#0,'',[rfReplaceAll]);
end;
function ReadFormat(const Name:string; out Value:string):Boolean;
{$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6)}
var Data:QMimeDataH; Bytes:QByteArrayH; Mime:WideString;
begin
  Value:=''; Mime:=UTF8Decode(Name);
  Data:=QClipboard_mimeData(QGuiApplication_clipboard(),QClipboardClipboard);
  Result:=(Data<>nil) and QMimeData_hasFormat(Data,@Mime); if not Result then Exit;
  Bytes:=QByteArray_create;
  try
    QMimeData_data(Data,Bytes,@Mime); SetLength(Value,QByteArray_size(Bytes));
    if Value<>'' then Move(QByteArray_constData(Bytes)^,Value[1],Length(Value));
  finally QByteArray_destroy(Bytes); end;
{$ELSE}
var Stream:TMemoryStream; Format:TClipboardFormat;
begin
  Value:=''; Format:=RegisterClipboardFormat(Name);
  Result:=Clipboard.HasFormat(Format); if not Result then Exit;
  Stream:=TMemoryStream.Create;
  try
    Result:=Clipboard.GetFormat(Format,Stream);
    if not Result then Exit;
    SetLength(Value,Stream.Size); Stream.Position:=0;
    if Value<>'' then Stream.ReadBuffer(Value[1],Length(Value));
  finally Stream.Free; end;
{$ENDIF}
  CleanClipboardText(Value);
end;
function ReadClipboardText:string;
{$IFDEF LCLgtk3}
begin Result:=Clipboard.AsText; CleanClipboardText(Result); end;
{$ELSE}
const Formats:array[0..2] of string=('text/plain;charset=utf-8','text/plain;charset=UTF-8','UTF8_STRING');
var Name:string;
  {$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6)}Data:QMimeDataH; Text:WideString;{$ENDIF}
begin
  { Some legacy STRING and rich-text targets encode characters as escapes. }
  for Name in Formats do
    if ReadFormat(Name,Result) and (Result<>'') then Exit;
  {$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6)}
  Data:=QClipboard_mimeData(QGuiApplication_clipboard(),QClipboardClipboard);
  if (Data=nil) or not QMimeData_hasText(Data) then Exit('');
  QMimeData_text(Data,@Text); Result:=UTF8Encode(Text);
  {$ELSE}Result:=Clipboard.AsText;{$ENDIF}
  CleanClipboardText(Result);
end;
{$ENDIF}
function ReadBodyClipboard:string;
begin if not ReadFormat(BodyFormat,Result) then Result:=ReadClipboardText; end;
function HasVisualClipboard:Boolean;
begin Result:=Clipboard.HasFormat(RegisterClipboardFormat(BodyFormat)); end;
procedure WriteVisualClipboard(const Source,Body:string);
begin
  Clipboard.Open;
  try
    WriteClipboardText(Source);
    Clipboard.AddFormat(RegisterClipboardFormat(BodyFormat),PChar(Body)^,Length(Body));
  finally Clipboard.Close; end;
end;
{$IFNDEF LCLgtk3}
type
  TClipboardAdapter=class(TComponent)
  private
    FPrevious:TSynCopyPasteEvent;
    procedure Paste(Sender:TObject; var Text:string; var Mode:TSynSelectionMode;
      Start:TPoint; var Action:TSynCopyPasteAction);
  end;
procedure TClipboardAdapter.Paste(Sender:TObject; var Text:string; var Mode:TSynSelectionMode;
  Start:TPoint; var Action:TSynCopyPasteAction);
var Value:string;
begin
  { Middle-click supplies the primary selection. Only replace a legacy
    clipboard representation with the Unicode text from that same clipboard. }
  if Action=scaPlainText then begin
    Value:=ReadClipboardText;
    if (Text<>Value) and (Text=Clipboard.AsText) then Text:=Value;
  end;
  if Assigned(FPrevious) then FPrevious(Sender,Text,Mode,Start,Action);
end;
procedure ConfigureClipboard(Editor:TSynEdit);
var I:Integer; Adapter:TClipboardAdapter;
begin
  for I:=0 to Editor.ComponentCount-1 do if Editor.Components[I] is TClipboardAdapter then Exit;
  Adapter:=TClipboardAdapter.Create(Editor); Adapter.FPrevious:=Editor.OnPaste; Editor.OnPaste:=@Adapter.Paste;
end;
{$ENDIF}
end.
