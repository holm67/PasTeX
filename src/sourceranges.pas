unit SourceRanges;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$modeswitch advancedrecords}
interface
uses Types;
type
  TSourceRange=record Start,Finish,Row,Col:Integer; end;
  TSourceRanges=array of TSourceRange;
  PSourceRanges=^TSourceRanges;
  TSourceBoundary=record
    Offset:Integer;
    Caption,Path:string;
    Ending,Collapsed:Boolean;
  end;
  TSourceBoundaries=array of TSourceBoundary;
  { Ordered replacements use zero-based byte ranges in the original source. }
  TSourceEdits=record
  private
    FItems:array of record First,After:Integer; Text:string; end;
    FCount:Integer;
  public
    procedure Add(const Source:string; First,After:Integer; const Text:string);
    function Apply(const Source:string):string;
    function MapOffset(Offset:Integer; WithinText:Boolean=False):Integer;
  end;
function SourceLineOffset(const Source:string; Line:Integer):Integer;
function SourceBytePoint(const Source:string; Offset:Integer):TPoint;
function AdvanceSourcePoint(const Source:string; First,After:Integer; Start:TPoint):TPoint;
function ClipSourceRanges(const Ranges:TSourceRanges; Offset,Count:Integer):TSourceRanges;
function SourceCovered(const Source:string; const Ranges:TSourceRanges):Boolean;
function SourceLineEndsAt(const Source:string; P:Integer):Boolean; inline;
function SourceLineBreak(const Source:string):string;
function MatchSourceBreaks(const Source,Text:string; First,After:Integer):string;
procedure InsertSourceLines(var Source:string; Position:Integer; const Text:string);
function ReplaceSourceRange(const Source:string; First,After:Integer; const Value:string=''):string;
{ Zero-based replacement [First,OldAfter) -> After[First,NewAfter).
  Keep UTF-8 characters whole, even when their leading bytes are equal. }
procedure SourceDifference(const Before,After:string; out First,OldAfter,NewAfter:Integer);
type
  TSourceSearchOption=(soMatchCase,soWholeWords,soPrevious,soReplaceAll);
  TSourceSearchOptions=set of TSourceSearchOption;
  TSourceMatches=record
    First,After,Index,Count:Integer;
    Edited:string;
  end;
{ Search the zero-based byte range [Start,Limit). Navigation wraps once. }
function SearchSource(const Source,Query,Replacement:string; Start,Limit,Origin:Integer;
  Options:TSourceSearchOptions):TSourceMatches;
implementation
uses Math, SysUtils, TeXUnicode;
procedure TSourceEdits.Add(const Source:string; First,After:Integer; const Text:string);
var Last:Integer;
begin
  Last:=FCount-1;
  if (First<0) or (First>After) or (After>Length(Source)) then Exit;
  if (Last>=0) and (First=FItems[Last].First) and (After=FItems[Last].After) then begin
    FItems[Last].Text:=Text; Exit;
  end;
  if (Last>=0) and (First<FItems[Last].After) then Exit;
  if (After-First=Length(Text)) and ((Text='') or CompareMem(@Source[First+1],@Text[1],Length(Text))) then Exit;
  if FCount=Length(FItems) then SetLength(FItems,8+FCount*2);
  FItems[FCount].First:=First; FItems[FCount].After:=After; FItems[FCount].Text:=Text;
  Inc(FCount);
end;
function TSourceEdits.Apply(const Source:string):string;
var I:Integer; N,P,Q,Count:SizeInt;
begin
  if FCount=0 then Exit(Source);
  if FItems[FCount-1].After>Length(Source) then raise ERangeError.Create('Source edit extends past the document.');
  N:=Length(Source);
  for I:=0 to FCount-1 do with FItems[I] do Inc(N,Length(Text)-(After-First));
  SetLength(Result,N); P:=1; Q:=1;
  for I:=0 to FCount-1 do with FItems[I] do begin
    Count:=First-P+1;
    if Count>0 then Move(Source[P],Result[Q],Count);
    Inc(Q,Count); Count:=Length(Text);
    if Count>0 then Move(Text[1],Result[Q],Count);
    Inc(Q,Count); P:=After+1;
  end;
  if P<=Length(Source) then Move(Source[P],Result[Q],Length(Source)-P+1);
end;
function TSourceEdits.MapOffset(Offset:Integer; WithinText:Boolean):Integer;
var I,Delta,N:Integer;
begin
  Delta:=0;
  for I:=0 to FCount-1 do with FItems[I] do begin
    if Offset<First then Break;
    if Offset<=After then begin
      N:=Length(Text);
      if WithinText and (Offset<After) and (Offset-First<N) then begin
        N:=Offset-First;
        while (N>0) and ((Byte(Text[N+1]) and $C0)=$80) do Dec(N);
      end;
      Exit(First+Delta+N);
    end;
    Inc(Delta,Length(Text)-(After-First));
  end;
  Result:=Offset+Delta;
end;
function SearchSource(const Source,Query,Replacement:string; Start,Limit,Origin:Integer;
  Options:TSourceSearchOptions):TSourceMatches;
var Pattern:array of record Letter:Cardinal; Fallback,Offset:Integer; end;
    P,N,Matched,Next,First,After,Unused,Written:Integer; C:Cardinal; Previous,Chosen:Boolean;
    Buffer:TAnsiStringBuilder;
  function Letter(const S:string):Cardinal; inline;
  begin
    Result:=NextUTF8CodePoint(S,P);
    if not (soMatchCase in Options) then Result:=FoldLetter(Result);
  end;
  procedure TakeMatch;
  begin
    Result.First:=First; Result.After:=After; Result.Index:=Result.Count;
  end;
begin
  Result:=Default(TSourceMatches);
  Start:=Max(0,Start); Limit:=Min(Length(Source),Limit);
  if (Query='') or (Start>=Limit) then Exit;
  { Prefix lengths avoid rescanning repeated text. Only the most recent
    query-length sequence of byte positions is needed for Unicode matches. }
  SetLength(Pattern,Length(Query)); N:=0; P:=1; Matched:=0;
  while P<=Length(Query) do begin
    C:=Letter(Query);
    while (Matched>0) and (Pattern[Matched].Letter<>C) do Matched:=Pattern[Matched-1].Fallback;
    if (N>0) and (Pattern[Matched].Letter=C) then Inc(Matched);
    Pattern[N].Letter:=C; Pattern[N].Fallback:=Matched; Inc(N);
  end;
  Previous:=soPrevious in Options; Chosen:=False;
  P:=Start+1; Matched:=0; Next:=0; Written:=0; Buffer:=nil;
  try
    while P<=Limit do begin
      Pattern[Next].Offset:=P-1; Inc(Next); if Next=N then Next:=0;
      C:=Letter(Source);
      while (Matched>0) and (Pattern[Matched].Letter<>C) do Matched:=Pattern[Matched-1].Fallback;
      if Pattern[Matched].Letter=C then Inc(Matched);
      if Matched<N then Continue;
      First:=Pattern[Next].Offset; After:=P-1;
      if After>Limit then Break;
      if (soWholeWords in Options) and
         (((First>Start) and (WordChar(Source,First,-1,Unused)=wcWord)) or
          ((After<Limit) and (WordChar(Source,After,1,Unused)=wcWord))) then begin
        Matched:=Pattern[N-1].Fallback; Continue;
      end;
      Matched:=0; Inc(Result.Count);
      if soReplaceAll in Options then begin
        if Buffer=nil then Buffer:=TAnsiStringBuilder.Create(Length(Source));
        Buffer.Append(Source,Written,First-Written).Append(Replacement);
        if Written=0 then Result.First:=First;
        Written:=After; Result.After:=After;
      end else if Previous then begin
        if (After<=Origin) or not Chosen then TakeMatch;
        if After<=Origin then Chosen:=True;
      end else if not Chosen then begin
        if (First>=Origin) or (Result.Count=1) then TakeMatch;
        if First>=Origin then Chosen:=True;
      end;
    end;
    if Buffer<>nil then begin
      Buffer.Append(Source,Written,Length(Source)-Written);
      Result.Edited:=Buffer.ToString;
    end;
  finally Buffer.Free; end;
end;
function SourceLineEndsAt(const Source:string; P:Integer):Boolean;
begin
  Result:=(Source[P]=#10) or ((Source[P]=#13) and ((P=Length(Source)) or (Source[P+1]<>#10)));
end;
function SourceLineBreak(const Source:string):string;
var P:Integer;
begin
  P:=Pos(#10,Source);
  if P=0 then begin
    if Pos(#13,Source)>0 then Exit(#13);
    Exit(LineEnding);
  end;
  if (P>1) and (Source[P-1]=#13) then Result:=#13#10 else Result:=#10;
end;
procedure InsertSourceLines(var Source:string; Position:Integer; const Text:string);
var Code,EOL:string;
begin
  if Text='' then Exit;
  Position:=EnsureRange(Position,1,Length(Source)+1);
  EOL:=SourceLineBreak(Source); Code:=Text;
  if (Position>1) and not (Source[Position-1] in [#10,#13]) then Code:=EOL+Code;
  if not (Code[Length(Code)] in [#10,#13]) then Code:=Code+EOL;
  Insert(Code,Source,Position);
end;
function ReplaceSourceRange(const Source:string; First,After:Integer; const Value:string):string;
var Tail:SizeInt;
begin
  First:=EnsureRange(First,0,Length(Source)); After:=EnsureRange(After,First,Length(Source));
  Tail:=Length(Source)-After;
  if (First=0) and (Tail=0) then Exit(Value);
  if (First=After) and (Value='') then Exit(Source);
  SetLength(Result,First+Length(Value)+Tail);
  if First>0 then Move(Source[1],Result[1],First);
  if Value<>'' then Move(Value[1],Result[First+1],Length(Value));
  if Tail>0 then Move(Source[After+1],Result[First+Length(Value)+1],Tail);
end;
function ClipSourceRanges(const Ranges:TSourceRanges; Offset,Count:Integer):TSourceRanges;
var R:TSourceRange; N:Integer;
begin
  Result:=nil;
  for R in Ranges do if (R.Finish>Offset) and (R.Start<Offset+Count) then begin
    N:=Length(Result); SetLength(Result,N+1);
    Result[N].Start:=Max(0,R.Start-Offset); Result[N].Finish:=Min(Count,R.Finish-Offset);
  end;
end;
function SourceCovered(const Source:string; const Ranges:TSourceRanges):Boolean;
var A,B:Integer; R:TSourceRange;
begin
  Result:=False; A:=1; B:=Length(Source);
  while (A<=B) and (Source[A]<=' ') do Inc(A);
  while (B>=A) and (Source[B]<=' ') do Dec(B);
  for R in Ranges do if (R.Start<=A-1) and (R.Finish>=B) then Exit(True);
end;
procedure SourceDifference(const Before,After:string; out First,OldAfter,NewAfter:Integer);
const Chunk=4096;
var Limit:Integer;
begin
  OldAfter:=Length(Before); NewAfter:=Length(After); Limit:=Min(OldAfter,NewAfter); First:=0;
  if Pointer(Before)=Pointer(After) then begin First:=Limit; Exit; end;
  while (Limit-First>=Chunk) and CompareMem(@Before[First+1],@After[First+1],Chunk) do Inc(First,Chunk);
  while (First<Limit) and (Before[First+1]=After[First+1]) do Inc(First);
  while (Min(OldAfter,NewAfter)-First>=Chunk) and
    CompareMem(@Before[OldAfter-Chunk+1],@After[NewAfter-Chunk+1],Chunk) do begin Dec(OldAfter,Chunk); Dec(NewAfter,Chunk); end;
  while (OldAfter>First) and (NewAfter>First) and (Before[OldAfter]=After[NewAfter]) do begin Dec(OldAfter); Dec(NewAfter); end;
  while (First>0) and (First<Length(Before)) and ((Byte(Before[First+1]) and $C0)=$80) do Dec(First);
  while (OldAfter<Length(Before)) and (NewAfter<Length(After)) and
    ((Byte(Before[OldAfter+1]) and $C0)=$80) do begin Inc(OldAfter); Inc(NewAfter); end;
end;
{ Start is the number of bytes already consumed. Count CRLF as one break
  even when the selection starts or ends between its two bytes. }
function NextSourceLine(const Source:string; Start,Limit:Integer; var LF:Integer):Integer;
var CR:Integer;
begin
  Result:=0;
  if Start>=Limit then Exit;
  if LF<=Start then begin
    LF:=IndexByte(Source[Start+1],Limit-Start,10);
    if LF<0 then LF:=Limit+1 else Inc(LF,Start+1);
  end;
  if LF<=Limit then Result:=LF;
  CR:=IndexByte(Source[Start+1],LF-Start-1,13);
  if (CR>=0) and SourceLineEndsAt(Source,Start+CR+1) then
    Result:=Start+CR+1;
end;
function MatchSourceBreaks(const Source,Text:string; First,After:Integer):string;
var I,J,P,LF,OldLF:Integer; EOL:string; Builder:TAnsiStringBuilder;
begin
  { Preserve the original separator on each replaced line. Additional lines
    inherit the separator at the insertion point. }
  I:=0; LF:=0; J:=NextSourceLine(Text,I,Length(Text),LF);
  if J=0 then Exit(Text);
  OldLF:=0; EOL:=SourceLineBreak(Source);
  Builder:=TAnsiStringBuilder.Create(Length(Text));
  try
    repeat
      if First<=After then begin
        P:=NextSourceLine(Source,First,Length(Source),OldLF);
        if P=0 then First:=Length(Source)+1
        else begin
          if (P>1) and (Source[P]=#10) and (Source[P-1]=#13) then EOL:=#13#10
          else EOL:=Source[P];
          First:=P;
        end;
      end;
      P:=J-1;
      if (P>I) and (Text[J]=#10) and (Text[P]=#13) then Dec(P);
      Builder.Append(Text,I,P-I).Append(EOL);
      I:=J; J:=NextSourceLine(Text,I,Length(Text),LF);
    until J=0;
    Result:=Builder.Append(Text,I,Length(Text)-I).ToString;
  finally Builder.Free; end;
end;
function SourceLineOffset(const Source:string; Line:Integer):Integer;
var After,LF:Integer;
begin
  Result:=0; LF:=0;
  while Line>1 do begin
    After:=NextSourceLine(Source,Result,Length(Source),LF);
    if After=0 then Break;
    Result:=After; Dec(Line);
  end;
end;
function AdvanceSourcePoint(const Source:string; First,After:Integer; Start:TPoint):TPoint;
var Next,LF:Integer;
begin
  After:=EnsureRange(After,0,Length(Source));
  if (First<0) or (First>After) then begin First:=0; Start:=Point(1,1); end;
  Result:=Start; LF:=0;
  repeat
    Next:=NextSourceLine(Source,First,After,LF);
    if Next=0 then Break;
    Inc(Result.Y); Result.X:=1; First:=Next;
  until False;
  Inc(Result.X,After-First);
  if (After>First) and (Source[After]=#13) then Dec(Result.X);
end;
function SourceBytePoint(const Source:string; Offset:Integer):TPoint;
begin Result:=AdvanceSourcePoint(Source,0,Offset,Point(1,1)); end;
end.
