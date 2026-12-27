{ SPDX-License-Identifier: GPL-3.0-or-later }
const SnapshotGroup=64; SnapshotBytes=4096;
function SamePart(const Source,Part:string; Start:Integer):Boolean; inline;
begin
  Result:=(Start>=0) and (Length(Part)<=Length(Source)-Start) and
    CompareMem(@Source[Start+1],Pointer(Part),Length(Part));
end;
procedure TDocumentSnapshot.TSnapshotText.Capture(const Value:string);
var NewParts:TStringArray; A,B,L,R,I,N:Integer;
begin
  if Length(Value)<=2*SnapshotBytes then begin Flat:=Value; Parts:=nil; Exit; end;
  Flat:='';
  { Match both ends independently so an insertion can reuse the entire suffix. }
  A:=0; B:=Length(Value); L:=0; R:=Length(Parts);
  while (L<R) and SamePart(Value,Parts[L],A) do begin Inc(A,Length(Parts[L])); Inc(L); end;
  if (L=R) and (A=B) then Exit;
  while (R>L) and (B-A>=Length(Parts[R-1])) and SamePart(Value,Parts[R-1],B-Length(Parts[R-1])) do begin
    Dec(R); Dec(B,Length(Parts[R]));
  end;
  { Fold a short adjacent piece into the edit on repeated keystrokes. }
  if (L>0) and (Length(Parts[L-1])<SnapshotBytes div 2) then begin Dec(L); Dec(A,Length(Parts[L])); end;
  if (R<Length(Parts)) and (Length(Parts[R])<SnapshotBytes div 2) then begin Inc(B,Length(Parts[R])); Inc(R); end;
  N:=L+(B-A+SnapshotBytes-1) div SnapshotBytes;
  SetLength(NewParts,N+Length(Parts)-R);
  for I:=0 to L-1 do NewParts[I]:=Parts[I];
  for I:=L to N-1 do begin
    NewParts[I]:=Copy(Value,A+1,Min(B-A,SnapshotBytes)); Inc(A,Length(NewParts[I]));
  end;
  for I:=R to High(Parts) do NewParts[N+I-R]:=Parts[I];
  Parts:=NewParts;
end;
function TDocumentSnapshot.TSnapshotText.Matches(const Value:string):Boolean;
var P,I:Integer;
begin
  if Parts=nil then Exit(Flat=Value);
  P:=0;
  for I:=0 to High(Parts) do begin
    if not SamePart(Value,Parts[I],P) then Exit(False);
    Inc(P,Length(Parts[I]));
  end;
  Result:=P=Length(Value);
end;
function TDocumentSnapshot.TSnapshotText.Text:string;
var P,I:Integer;
begin
  if Parts=nil then Exit(Flat);
  P:=0; for I:=0 to High(Parts) do Inc(P,Length(Parts[I]));
  SetLength(Result,P); P:=1;
  for I:=0 to High(Parts) do AppendSource(Result,Parts[I],P);
end;
constructor TDocumentSnapshot.Create(Document:TTeXDocument; Base:TDocumentSnapshot; Index,Offset:Integer);
var G,I,Start,N:Integer;
begin
  inherited Create;
  BlockIndex:=Index; Caret:=Offset; FPreambleOnly:=Document.PreambleOnly;
  if Base<>nil then begin FHeader:=Base.FHeader; FFooter:=Base.FFooter; end;
  FHeader.Capture(Document.Preamble); FFooter.Capture(Document.Ending);
  FCount:=Document.Blocks.Count;
  SetLength(FGroups,(FCount+SnapshotGroup-1) div SnapshotGroup);
  for G:=0 to High(FGroups) do begin
    Start:=G*SnapshotGroup; N:=Min(SnapshotGroup,FCount-Start);
    if (Base<>nil) and (G<Length(Base.FGroups)) and (Length(Base.FGroups[G])=N) then begin
      I:=0;
      while (I<N) and Base.FGroups[G][I].Matches(Document.Blocks[Start+I]) do Inc(I);
      if I=N then begin FGroups[G]:=Base.FGroups[G]; Continue; end;
    end;
    SetLength(FGroups[G],N);
    for I:=0 to N-1 do begin
      if (Base<>nil) and (Start+I<Base.Count) then FGroups[G][I]:=Base.FGroups[G][I];
      FGroups[G][I].Capture(Document.Blocks[Start+I]);
    end;
  end;
end;
function TDocumentSnapshot.GetPreamble:string;
begin Result:=FHeader.Text; end;
function TDocumentSnapshot.GetBlock(Index:Integer):string;
begin Result:=FGroups[Index div SnapshotGroup][Index mod SnapshotGroup].Text; end;
procedure TDocumentSnapshot.Apply(Document:TTeXDocument);
var I:Integer;
begin
  Document.Preamble:=Preamble; Document.Ending:=FFooter.Text; Document.PreambleOnly:=FPreambleOnly;
  Document.Blocks.BeginUpdate;
  try
    while Document.Blocks.Count>Count do Document.Blocks.Delete(Document.Blocks.Count-1);
    for I:=0 to Count-1 do
      if I>=Document.Blocks.Count then Document.Blocks.Add(Blocks[I])
      else if not FGroups[I div SnapshotGroup][I mod SnapshotGroup].Matches(Document.Blocks[I]) then Document.Blocks[I]:=Blocks[I];
  finally Document.Blocks.EndUpdate; end;
end;

constructor TDocumentHistory.Create;
begin
  inherited Create;
  FStack[True]:=TObjectList.Create(True); FStack[False]:=TObjectList.Create(True);
end;

destructor TDocumentHistory.Destroy;
begin
  FStack[True].Free; FStack[False].Free;
  inherited Destroy;
end;

procedure TDocumentHistory.Clear;
begin FStack[True].Clear; FStack[False].Clear; FRecorded:=False; end;

procedure TDocumentHistory.BeginAction;
begin Inc(FActionDepth); end;

procedure TDocumentHistory.EndAction;
begin
  Dec(FActionDepth);
  if FActionDepth=0 then FRecorded:=False;
end;

procedure TDocumentHistory.Remember(Document:TTeXDocument; BlockIndex,Caret:Integer);
var Limit:Integer;
begin
  { A single insertion can change both the package list and the body. }
  if FRecorded then Exit;
  { Snapshots share unchanged paragraph strings. Limit the list of references
    for long documents as well as the total number of editing steps. }
  Limit:=EnsureRange(262144 div Max(1,Document.Blocks.Count),8,100);
  FStack[True].Add(TDocumentSnapshot.Create(Document,Previous(True,1),BlockIndex,Caret));
  FRecorded:=FActionDepth>0;
  while FStack[True].Count>Limit do FStack[True].Delete(0);
  FStack[False].Clear;
end;

function TDocumentHistory.Count(Undoing:Boolean):Integer;
begin Result:=FStack[Undoing].Count; end;

function TDocumentHistory.Previous(Undoing:Boolean; Steps:Integer):TDocumentSnapshot;
begin
  if (Steps<1) or (Steps>Count(Undoing)) then Exit(nil);
  Result:=TDocumentSnapshot(FStack[Undoing][Count(Undoing)-Steps]);
end;

function TDocumentHistory.Restore(Document:TTeXDocument; Undoing:Boolean; Steps:Integer; var BlockIndex,Caret:Integer):Boolean;
var FromList,ToList:TObjectList; Snapshot:TDocumentSnapshot;
begin
  Snapshot:=Previous(Undoing,Steps); Result:=Snapshot<>nil;
  if not Result then Exit;
  FromList:=FStack[Undoing]; ToList:=FStack[not Undoing];
  ToList.Add(TDocumentSnapshot.Create(Document,Previous(Undoing,1),BlockIndex,Caret));
  while Steps>1 do begin ToList.Add(FromList.Extract(FromList.Last)); Dec(Steps); end;
  Snapshot.Apply(Document); BlockIndex:=Snapshot.BlockIndex; Caret:=Snapshot.Caret;
  FromList.Delete(FromList.Count-1);
end;
