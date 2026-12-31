unit LinkedSource;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, TeXProject, SourceBuffers, SourceRanges;
type
  { The editing buffer expands body inputs; file buffers retain the original
    input commands. No generated markers are written into a user's files. }
  TLinkedSource=class
  private type
    TEdit=record
      Path,Before,After:string;
      Offset:Integer;
    end;
    TEdits=array of TEdit;
  private
    FFiles,FOriginal:TSourceBuffers;
    FStack,FCached,FCollapsed:TStringList;
    FRoot,FText,FHeader,FTextKey,FEngine:string;
    FProject:TTeXProject;
    FSpans:array of record
      Path:string;
      Parent,First,BodyFirst,BodyAfter,After,FileFirst,CommandFirst,CommandAfter:Integer;
    end;
    FHistory:array of record
      BeforeKey,AfterKey:string;
      Edits:TEdits;
    end;
    FHistoryAt:Integer;
    FActive:Boolean;
    FBytes:SizeInt;
    function ReadFile(const Path:string):string;
    function HasBuffer(const Path:string):Boolean;
    procedure Rebuild(const Edited:string='');
    procedure HistoryEdit(const Edits:TEdits; Forward:Boolean);
    function Commit(const Edits:TEdits; const Value,Key:string; RequireExact:Boolean):Boolean;
    function FileOffset(Span,Offset:Integer):Integer;
    function OwnerOf(A,B:Integer):Integer;
  public
    Warning:string;
    constructor Create;
    destructor Destroy; override;
    procedure Load(const Source,Path:string; Project:TTeXProject; FromDisk:Boolean=False);
    function Apply(const Value:string; out Error:string):Boolean;
    function ReplaceAll(const Query,Replacement,Edited:string; First,Limit:Integer;
      Options:TSourceSearchOptions):Boolean;
    procedure SetExpanded(Value:Boolean);
    function FileExpanded(const Path:string):Boolean;
    procedure ToggleFile(const Path:string);
    function CollapsedRanges:TSourceRanges;
    procedure Refresh(Project:TTeXProject);
    function FileSource(const Path:string):string;
    function OriginalSource(const Path:string):string;
    function FileAt(Offset:Integer; out LocalOffset:Integer):string;
    function FilePosition(const Path:string):Integer;
    function ViewOffset(const Path:string; Offset:Integer):Integer;
    function Boundaries:TSourceBoundaries;
    procedure Sources(Project:TTeXProject);
    procedure ChangedFiles(Files:TStrings);
    function IncludedFileWithID(const Key:string):string;
    procedure Save(const RootPath:string);
    property Text:string read FText;
    property Root:string read FRoot;
    property Expanded:Boolean read FActive;
    property Engine:string read FEngine;
    property Files:TSourceBuffers read FFiles;
  end;
function SourceFingerprint(const Data:string):string;
function MatchesSavedFile(const Path,Key,Value:string):Boolean;
implementation
uses Math, MD5, TeXDocument, AtomicFiles, TeXMacros, TeXInputs, Contnrs;
type TLinkedInputs=class
  Inputs:TTeXInputs;
  Folders:TStringArray;
  Context,Preamble,Engine:string;
  First,After,Mode:Integer;
  Revision:QWord;
  Ready:Boolean;
end;
function SourceFingerprint(const Data:string):string;
begin Result:=MD5Print(MD5String(Data)); end;
function MatchesSavedFile(const Path,Key,Value:string):Boolean;
var Current:string;
begin
  if Key='' then Exit(True);
  if not FileExists(Path) then Exit(False);
  Current:=MD5Print(MD5File(Path,65536));
  Result:=(Current=Key) or (Current=SourceFingerprint(Value));
end;
function DiskSource(const Path:string):string;
begin
  if FileExists(Path) then Result:=ReadTeXSourceFile(Path) else Result:='';
end;
constructor TLinkedSource.Create;
begin
  inherited Create;
  FFiles:=TSourceBuffers.Create; FOriginal:=TSourceBuffers.Create; FStack:=TStringList.Create;
  FCached:=TStringList.Create; FCached.OwnsObjects:=True; FCached.Sorted:=True;
  FCollapsed:=TStringList.Create; FCollapsed.Sorted:=True;
  {$IFDEF UNIX}FStack.CaseSensitive:=True; FCached.CaseSensitive:=True; FCollapsed.CaseSensitive:=True;{$ENDIF}
end;
destructor TLinkedSource.Destroy;
begin
  FCollapsed.Free; FCached.Free; FStack.Free; FOriginal.Free; FFiles.Free; inherited;
end;
function TLinkedSource.HasBuffer(const Path:string):Boolean;
begin Result:=(FFiles.IndexOf(Path)>=0) or ((FProject<>nil) and FProject.HasBuffer(Path)); end;
function TLinkedSource.ReadFile(const Path:string):string;
var I:Integer; Disk:string;
begin
  I:=FFiles.IndexOf(Path); if I>=0 then Exit(FFiles.ValueFromIndex[I]);
  if FProject<>nil then begin
    if not FProject.TryReadSource(Path,Result,@Disk) then raise EReadError.Create(FProject.Warning);
    if Length(Result)>MaxProjectBytes then raise EReadError.Create('Subfile exceeds 8 MiB: '+Path);
  end else begin
    if not FileExists(Path) then raise EReadError.Create('Cannot read subfile: '+Path);
    Result:=ReadTeXSourceFile(Path,MaxProjectBytes); Disk:=Result;
  end;
  FFiles[Path]:=Result; FOriginal[Path]:=Disk;
end;
procedure TLinkedSource.Load(const Source,Path:string; Project:TTeXProject; FromDisk:Boolean);
begin
  FFiles.Clear; FOriginal.Clear; FCached.Clear; FCollapsed.Clear; FHistory:=nil; FHistoryAt:=0;
  FRoot:=ExpandFileName(Path); FFiles[FRoot]:=Source;
  if FromDisk then FOriginal[FRoot]:=Source else FOriginal[FRoot]:=DiskSource(FRoot);
  FEngine:='pdflatex'; if Project<>nil then FEngine:=Project.Engine;
  FProject:=Project; FActive:=True;
  try Rebuild; finally FProject:=nil; end;
end;
procedure TLinkedSource.Rebuild(const Edited:string);
var Buffer:TProjectText;
  function SameFolders(const A,B:TStringArray):Boolean;
  var I:Integer;
  begin
    Result:=Length(A)=Length(B); if not Result then Exit;
    for I:=0 to High(A) do if not SameFileName(A[I],B[I]) then Exit(False);
  end;
  function InputsFor(const Path,Source:string; Mode:Integer; const Folders:TStringArray):TLinkedInputs;
  var I,Base:Integer; FileBuffer:TSourceBuffer; Doc:TTeXDocument;
  begin
    I:=FCached.IndexOf(Path);
    if I<0 then begin Result:=TLinkedInputs.Create; FCached.AddObject(Path,Result); end
    else Result:=TLinkedInputs(FCached.Objects[I]);
    FileBuffer:=FFiles.Buffer(FFiles.IndexOf(Path));
    if Result.Ready and (Result.Revision=FileBuffer.Revision) and (Result.Mode=Mode) and (Result.Engine=FEngine) and
      SameFolders(Result.Folders,Folders) and
      ((Mode=1) or (Result.Context=FHeader)) then begin
      if Mode=1 then FHeader:=Result.Preamble;
      Exit;
    end;
    Result.Folders:=Folders; Result.First:=0; Result.After:=Length(Source); Base:=0;
    if Mode=1 then begin
      { The master retains its entire body and ending. Only a standalone
        subfile needs a full parse to identify its closing boundary. }
      Base:=TeXHeaderLength(Source); FHeader:=Copy(Source,1,Base); Result.Preamble:=FHeader;
    end else if Mode=2 then begin
      Doc:=TTeXDocument.Create;
      try
        Doc.Parse(Source); Base:=Length(Doc.Preamble);
        if Base>0 then begin Result.First:=Base; Result.After:=Length(Source)-Length(Doc.Ending); end;
      finally Doc.Free; end;
    end;
    if MayHaveInputs(Source) then Result.Inputs:=DocumentInputs(Copy(Source,Base+1,Result.After-Base),Path,FHeader,FEngine,Folders,@HasBuffer)
    else Result.Inputs:=nil;
    for I:=0 to High(Result.Inputs) do begin Inc(Result.Inputs[I].First,Base); Inc(Result.Inputs[I].After,Base); end;
    Result.Context:=FHeader; Result.Engine:=FEngine; Result.Mode:=Mode; Result.Revision:=FileBuffer.Revision; Result.Ready:=True;
  end;
  procedure Expand(const Path:string; Parent,CommandFirst,CommandAfter:Integer; IsSubfile,IncludeBreak,ControlSpace,FollowingLine:Boolean; const Folders:TStringArray);
  var Source:string; Inputs:TLinkedInputs; Link:TTeXInput;
      N,A,B,P,Mode:Integer;
  begin
    Source:=ReadFile(Path); Mode:=0; if Parent<0 then Mode:=1 else if IsSubfile then Mode:=2;
    Inputs:=InputsFor(Path,Source,Mode,Folders); A:=Inputs.First;
    B:=Max(A,InputBodyEnd(Source,Inputs.After,FollowingLine));
    N:=Length(FSpans); SetLength(FSpans,N+1);
    FSpans[N].Path:=Path; FSpans[N].Parent:=Parent; FSpans[N].First:=Buffer.Position;
    FSpans[N].CommandFirst:=CommandFirst; FSpans[N].CommandAfter:=CommandAfter;
    FSpans[N].FileFirst:=A; FSpans[N].BodyFirst:=Buffer.BeginInput(IncludeBreak,ControlSpace);
    FStack.Add(Path); P:=A;
    try
      for Link in Inputs.Inputs do begin
        if not Link.Included or (Link.Path='') then Continue;
        if FBytes>MaxProjectBytes then begin Warning:='Expanded project exceeds 8 MiB'; Break; end;
        if FStack.IndexOf(Link.Path)>=0 then begin Warning:='Recursive subfile: '+Link.Path; Continue; end;
        if FStack.Count>32 then begin Warning:='Subfile nesting exceeds 32 levels'; Continue; end;
        { Cache before recursing, so empty unsaved files remain editable. }
        try Inc(FBytes,Length(ReadFile(Link.Path)));
        except on E:Exception do begin Warning:=E.Message; Continue; end; end;
        { Keep an empty file as an input target: a zero-length expansion
          would steal the caret at the start of the following master text. }
        if FileSource(Link.Path)='' then Continue;
        if FBytes>MaxProjectBytes then begin Warning:='Expanded project exceeds 8 MiB'; Break; end;
        Buffer.Append(Source,P,Link.First);
        Expand(Link.Path,N,Link.First,Link.After,Link.Subfile,Link.ClearPage,
          EndsTeXControlWord(Source,Link.First),not Link.ClearPage and InputEndsLine(Source,Link.After,B,FollowingLine),Link.Folders);
        P:=Link.After;
      end;
      Buffer.Append(Source,P,B);
    finally FStack.Delete(FStack.Count-1); end;
    FSpans[N].BodyAfter:=Buffer.Position;
    if Parent>=0 then Buffer.EndInput(FSpans[N].BodyFirst,IncludeBreak,FollowingLine);
    FSpans[N].After:=Buffer.Position;
  end;
begin
  Warning:=''; FTextKey:=''; FSpans:=nil; FStack.Clear; FBytes:=Length(FileSource(FRoot));
  if not FActive then begin FText:=FileSource(FRoot); Exit; end;
  Buffer:=TProjectText.Create(FileSource(FRoot));
  try
    Expand(FRoot,-1,0,0,False,False,False,False,nil); FText:=Buffer.Finish(Edited);
  finally Buffer.Free; end;
end;
procedure TLinkedSource.HistoryEdit(const Edits:TEdits; Forward:Boolean);
var Change:TEdit; OldText,NewText:string;
begin
  for Change in Edits do with Change do begin
    if Forward then begin OldText:=Before; NewText:=After; end
    else begin OldText:=After; NewText:=Before; end;
    FFiles[Path]:=ReplaceSourceRange(FileSource(Path),Offset,Offset+Length(OldText),NewText);
  end;
end;

function TLinkedSource.Commit(const Edits:TEdits; const Value,Key:string; RequireExact:Boolean):Boolean;
var BeforeKey,Original:string; I:Integer;
begin
  BeforeKey:=FTextKey; if BeforeKey='' then BeforeKey:=SourceFingerprint(FText);
  Original:=FText; Result:=False;
  try
    HistoryEdit(Edits,True); Rebuild(Value);
    Result:=not RequireExact or (FText=Value);
  finally
    if not Result then begin
      HistoryEdit(Edits,False); Rebuild(Original); FTextKey:=BeforeKey;
    end;
  end;
  if not Result then Exit;
  if FText=Value then FTextKey:=Key else FTextKey:=SourceFingerprint(FText);
  if FHistoryAt=100 then begin
    for I:=1 to High(FHistory) do FHistory[I-1]:=FHistory[I]; Dec(FHistoryAt);
  end;
  SetLength(FHistory,FHistoryAt+1);
  FHistory[FHistoryAt].BeforeKey:=BeforeKey; FHistory[FHistoryAt].AfterKey:=FTextKey;
  FHistory[FHistoryAt].Edits:=Edits; Inc(FHistoryAt);
end;

function TLinkedSource.FileOffset(Span,Offset:Integer):Integer;
var I:Integer;
begin
  Result:=FSpans[Span].FileFirst+Offset-FSpans[Span].BodyFirst;
  for I:=Span+1 to High(FSpans) do if (FSpans[I].Parent=Span) and (FSpans[I].After<=Offset) then
    Inc(Result,FSpans[I].CommandAfter-FSpans[I].CommandFirst-FSpans[I].After+FSpans[I].First);
end;
function TLinkedSource.OwnerOf(A,B:Integer):Integer;
var I:Integer;
begin
  Result:=0;
  for I:=1 to High(FSpans) do with FSpans[I] do
    if (A>=BodyFirst) and (B<=BodyAfter) and
       ((A<After) or ((A>BodyFirst) and not (FText[A] in [#10,#13]))) then Result:=I;
end;
function TLinkedSource.Apply(const Value:string; out Error:string):Boolean;
var A,B,C,I,Owner,P,Q,Target:Integer; Key,Source:string; Edits:TEdits;
begin
  Result:=True; Error:=''; if Value=FText then Exit;
  if not FActive then begin FFiles[FRoot]:=Value; FText:=Value; FTextKey:=''; Exit; end;
  Key:=SourceFingerprint(Value);
  Target:=-1;
  for I:=High(FHistory) downto 0 do begin
    if FHistory[I].AfterKey=Key then begin Target:=I+1; Break; end;
    if FHistory[I].BeforeKey=Key then begin Target:=I; Break; end;
  end;
  if Target>=0 then begin
    while FHistoryAt>Target do begin Dec(FHistoryAt); HistoryEdit(FHistory[FHistoryAt].Edits,False); end;
    while FHistoryAt<Target do begin HistoryEdit(FHistory[FHistoryAt].Edits,True); Inc(FHistoryAt); end;
    Rebuild(Value); if FText=Value then FTextKey:=Key; Exit;
  end;
  SourceDifference(FText,Value,A,B,C);
  Owner:=OwnerOf(A,B);
  for I:=Owner+1 to High(FSpans) do if (FSpans[I].Parent=Owner) and
    (A<FSpans[I].After) and (B>FSpans[I].First) then begin
    Error:='Edit one source file at a time. Turn off Subfiles in place to edit the input commands.';
    Exit(False);
  end;
  P:=FileOffset(Owner,A); Q:=FileOffset(Owner,B); Source:=FileSource(FSpans[Owner].Path);
  SetLength(Edits,1);
  Edits[0].Path:=FSpans[Owner].Path; Edits[0].Offset:=P;
  Edits[0].Before:=Copy(Source,P+1,Q-P); Edits[0].After:=Copy(Value,A+1,C-A);
  Result:=Commit(Edits,Value,Key,False);
end;

function TLinkedSource.ReplaceAll(const Query,Replacement,Edited:string; First,Limit:Integer;
  Options:TSourceSearchOptions):Boolean;
var Seen:array of Boolean; Edits:TEdits; I,J,N:Integer;
  procedure Prepare(Span:Integer);
  var Buffer:TProjectText; Source,Changed:string; Local,View,J,A,B,C:Integer;
    procedure AddPart(Stop:Integer);
    var Hits:TSourceMatches; Piece:string;
    begin
      if (Stop<=First) or (View>=Limit) then Buffer.Append(Source,Local,Local+Stop-View)
      else begin
        Piece:=Copy(Source,Local+1,Stop-View);
        Hits:=SearchSource(Piece,Query,Replacement,First-View,Limit-View,0,Options+[soReplaceAll]);
        if Hits.Count>0 then Piece:=Hits.Edited;
        Buffer.Append(Piece);
      end;
    end;
  begin
    Source:=FileSource(FSpans[Span].Path); Buffer:=TProjectText.Create;
    try
      Local:=FSpans[Span].FileFirst; View:=FSpans[Span].BodyFirst;
      Buffer.Append(Source,0,Local);
      { Keep each input directive intact and search its own file once. }
      for J:=Span+1 to High(FSpans) do with FSpans[J] do begin
        if Parent<Span then Break;
        if Parent<>Span then Continue;
        AddPart(First);
        Buffer.Append(Source,CommandFirst,CommandAfter);
        Local:=CommandAfter; View:=After;
      end;
      AddPart(FSpans[Span].BodyAfter);
      Buffer.Append(Source,Local+FSpans[Span].BodyAfter-View,Length(Source));
      Changed:=Buffer.Finish(Source);
    finally Buffer.Free; end;
    if Changed=Source then Exit;
    SourceDifference(Source,Changed,A,B,C);
    Edits[N].Offset:=A; Edits[N].Path:=FSpans[Span].Path;
    Edits[N].Before:=Copy(Source,A+1,B-A); Edits[N].After:=Copy(Changed,A+1,C-A);
    Inc(N);
  end;
begin
  if (Length(FSpans)<2) or (Edited=FText) then Exit(True);
  SetLength(Seen,FFiles.Count); SetLength(Edits,FFiles.Count); N:=0;
  for I:=0 to High(FSpans) do begin
    J:=FFiles.IndexOf(FSpans[I].Path);
    if J<0 then Exit(False);
    if Seen[J] then Continue;
    Seen[J]:=True; Prepare(I);
  end;
  SetLength(Edits,N);
  { A match across an input boundary or a generated separator cannot be
    written to a single owner. Accept only an exact reconstruction. }
  Result:=(N>0) and Commit(Edits,Edited,SourceFingerprint(Edited),True);
end;
procedure TLinkedSource.SetExpanded(Value:Boolean);
begin FActive:=Value; FHistory:=nil; FHistoryAt:=0; Rebuild; end;
function TLinkedSource.FileExpanded(const Path:string):Boolean;
begin Result:=FCollapsed.IndexOf(Path)<0; end;
procedure TLinkedSource.ToggleFile(const Path:string);
var I:Integer;
begin
  I:=FCollapsed.IndexOf(Path);
  if I>=0 then FCollapsed.Delete(I) else FCollapsed.Add(Path);
end;
function TLinkedSource.CollapsedRanges:TSourceRanges;
var I,N:Integer;
begin
  Result:=nil; if not FActive then Exit;
  for I:=1 to High(FSpans) do if not FileExpanded(FSpans[I].Path) then begin
    N:=Length(Result);
    if (N>0) and (FSpans[I].First<Result[N-1].Finish) then Continue;
    SetLength(Result,N+1); Result[N].Start:=FSpans[I].First; Result[N].Finish:=FSpans[I].After;
  end;
end;
procedure TLinkedSource.Refresh(Project:TTeXProject);
var I:Integer; Path,Value,Disk:string;
begin
  if FEngine<>Project.Engine then begin FEngine:=Project.Engine; FHistory:=nil; FHistoryAt:=0; end;
  for I:=0 to FFiles.Count-1 do begin
    Path:=FFiles.Names[I]; if Path=FRoot then Continue;
    if (FileSource(Path)<>OriginalSource(Path)) or not Project.TryReadSource(Path,Value,@Disk) then Continue;
    if Disk=Value then FOriginal[Path]:=Disk;
    if Value<>FileSource(Path) then begin FFiles[Path]:=Value; FHistory:=nil; FHistoryAt:=0; end;
  end;
  FProject:=Project; try Rebuild; finally FProject:=nil; end;
end;
function TLinkedSource.FileSource(const Path:string):string;
begin Result:=FFiles.Values[ExpandFileName(Path)]; end;
function TLinkedSource.OriginalSource(const Path:string):string;
begin Result:=FOriginal.Values[ExpandFileName(Path)]; end;
function TLinkedSource.FileAt(Offset:Integer; out LocalOffset:Integer):string;
var Owner:Integer;
begin
  Result:=FRoot; LocalOffset:=Offset; if not FActive then Exit;
  Owner:=OwnerOf(Offset,Offset);
  Result:=FSpans[Owner].Path; LocalOffset:=FileOffset(Owner,Offset);
end;
function TLinkedSource.FilePosition(const Path:string):Integer;
var I:Integer;
begin
  Result:=-1;
  for I:=1 to High(FSpans) do if SameFileName(Path,FSpans[I].Path) then Exit(FSpans[I].BodyFirst);
end;
function TLinkedSource.ViewOffset(const Path:string; Offset:Integer):Integer;
var I,J:Integer;
begin
  Result:=Offset; if not FActive then Exit;
  Result:=-1;
  for I:=0 to High(FSpans) do if SameFileName(Path,FSpans[I].Path) then begin
    Result:=FSpans[I].BodyFirst+Offset-FSpans[I].FileFirst;
    for J:=I+1 to High(FSpans) do if FSpans[J].Parent=I then begin
      if Offset<FSpans[J].CommandFirst then Break;
      if Offset<FSpans[J].CommandAfter then Exit(FSpans[J].BodyFirst);
      Inc(Result,FSpans[J].After-FSpans[J].First-FSpans[J].CommandAfter+FSpans[J].CommandFirst);
    end;
    Exit(EnsureRange(Result,FSpans[I].BodyFirst,FSpans[I].BodyAfter));
  end;
end;
function TLinkedSource.Boundaries:TSourceBoundaries;
var I,J,N,P,A,B:Integer; Item:TSourceBoundary; Command:string;
begin
  Result:=nil; if not FActive then Exit;
  for I:=1 to High(FSpans) do begin
    J:=FSpans[I].Parent;
    while (J>0) and FileExpanded(FSpans[J].Path) do J:=FSpans[J].Parent;
    if J>0 then Continue;
    P:=FSpans[I].CommandFirst+1;
    Command:=ReadTeXCommand(FileSource(FSpans[FSpans[I].Parent].Path),P);
    { Paragraph blocks own trailing whitespace. A child's leading newline
      must not attach its opening separator to the preceding file's block. }
    A:=FSpans[I].BodyFirst; B:=FSpans[I].BodyAfter;
    while (A<B) and (FText[A+1] in [' ',#9,#10,#13]) do Inc(A);
    while (B>A) and (FText[B] in [' ',#9,#10,#13]) do Dec(B);
    N:=Length(Result); SetLength(Result,N+1);
    Result[N].Offset:=A; Result[N].Path:=FSpans[I].Path;
    Result[N].Caption:=Command+': '+RelativeTeXPath(ExtractFilePath(FRoot),FSpans[I].Path);
    Result[N].Collapsed:=not FileExpanded(FSpans[I].Path);
    if Result[N].Collapsed then begin
      Result[N].Caption:=Result[N].Caption+' [show]';
    end else begin
      SetLength(Result,N+2); Result[N+1]:=Result[N]; Result[N+1].Offset:=B; Result[N+1].Ending:=True;
      Result[N].Caption:=Result[N].Caption+' [hide]';
    end;
  end;
  for I:=1 to High(Result) do begin
    Item:=Result[I]; J:=I;
    { Nested files can end at the same byte; close the inner file first. }
    while (J>0) and ((Result[J-1].Offset>Item.Offset) or
      ((Result[J-1].Offset=Item.Offset) and Result[J-1].Ending and Item.Ending)) do begin
      Result[J]:=Result[J-1]; Dec(J);
    end;
    Result[J]:=Item;
  end;
end;
procedure TLinkedSource.Sources(Project:TTeXProject);
var I:Integer;
begin for I:=0 to FFiles.Count-1 do Project.SetSource(FFiles.Names[I],FFiles.ValueFromIndex[I]); end;
procedure TLinkedSource.ChangedFiles(Files:TStrings);
var I:Integer;
begin
  Files.Clear;
  for I:=0 to FFiles.Count-1 do if FFiles.ValueFromIndex[I]<>FOriginal.Values[FFiles.Names[I]] then Files.Add(FFiles.Names[I]);
end;
function TLinkedSource.IncludedFileWithID(const Key:string):string;
var I:Integer;
begin
  for I:=0 to FFiles.Count-1 do
    if (FFiles.Names[I]<>FRoot) and (DocumentFileID(FFiles.Names[I])=Key) then Exit(FFiles.Names[I]);
  Result:='';
end;
procedure TLinkedSource.Save(const RootPath:string);
var Changed,Targets:TStringList; I:Integer; Path,Value,Disk,RootName,Key:string; Pending:TObjectList;
begin
  RootName:=ExpandFileName(RootPath);
  if not SameFileName(ExtractFileDir(RootName),ExtractFileDir(FRoot)) then
    raise Exception.Create('Save this project in its current directory to preserve relative subfile paths.');
  if not SameFileName(RootName,FRoot) then begin
    Path:=IncludedFileWithID(DocumentFileID(RootName));
    if Path<>'' then raise Exception.Create('Choose a main file separate from the included file '+Path);
  end;
  Changed:=TStringList.Create; Targets:=TStringList.Create; Pending:=TObjectList.Create(True);
  try
    {$IFDEF UNIX}Changed.CaseSensitive:=True;{$ENDIF}
    Targets.Sorted:=True; Targets.CaseSensitive:=True; Targets.UseLocale:=False;
    ChangedFiles(Changed);
    if Changed.IndexOf(FRoot)<0 then Changed.Add(FRoot);
    { Check every buffer and finish every write before replacing the originals. }
    for I:=0 to Changed.Count-1 do begin
      Path:=Changed[I]; Disk:=DiskSource(Path); Value:=FileSource(Path);
      if (Disk<>OriginalSource(Path)) and (Disk<>Value) then
        raise Exception.Create('File changed outside this project: '+Path+'. Reopen it before saving.');
      if (Path=FRoot) and (RootName<>Path) then begin Path:=RootName; Disk:=DiskSource(Path); end;
      if (Disk=Value) and FileExists(Path) then Continue;
      Key:=DocumentFileID(Path);
      if Targets.IndexOf(Key)>=0 then
        raise Exception.Create('Two edited files refer to the same destination: '+Path);
      Targets.Add(Key); Pending.Add(TStagedFile.Create(Path,Value));
    end;
    for I:=0 to Pending.Count-1 do TStagedFile(Pending[I]).Commit;
    Path:=RootName;
    if Path<>FRoot then begin
      Value:=FileSource(FRoot); FFiles.Delete(FFiles.IndexOf(FRoot)); FRoot:=Path; FFiles[Path]:=Value;
      FHistory:=nil; FHistoryAt:=0;
      Rebuild;
    end;
    FOriginal.Assign(FFiles);
  finally Pending.Free; Targets.Free; Changed.Free; end;
end;
end.
