unit ProseEditing;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, MathModel, ParagraphModel;
{ Visual ranges exclude formatting syntax. Operations split wrappers at those
  ranges, keeping each resulting fragment valid TeX. Source offsets are bytes. }
function ProseFragment(Root:TMathNode; const Source:string; A,B:Integer;
  const StripCommand:string=''):string;
function BodyClipboardFragment(Root:TMathNode; const Source:string; A,B:Integer;
  MathMode:Boolean=False):string;
function ReplaceProseRange(Root:TMathNode; const Source:string; A,B:Integer;
  const Value:string; out Caret:Integer; CompactStyles:Boolean=True):string;
procedure CompactProseFormatting(var Source:string; var A,B:Integer);
function ToggleSourceComment(const Source:string):string;
implementation
uses TeXTextStyle, TeXMacros, SourceRanges;
function ProseFragment(Root:TMathNode; const Source:string; A,B:Integer;
  const StripCommand:string):string;
var Index:TMathSourceIndex;
  function Slice(Node:TMathNode):string;
  var L,R,C,D,I,First,P:Integer; Body,Prefix,Command:string; Child,Content:TMathNode; Styled:Boolean;
    function Part(Start,Count:Integer):string;
    var Left,Right:Integer;
    begin
      Left:=Max(A,Start); Right:=Min(B,Start+Count);
      Result:=Copy(Source,Left+1,Max(0,Right-Left));
    end;
  begin
    Result:=''; L:=Node.SourceStart; R:=L+MathSourceLength(Node);
    if (A>=R) or (B<=L) then Exit;
    if (StripCommand='') and (A<=L) and (R<=B) then Exit(Copy(Source,L+1,R-L));
    Prefix:=Node.Prefix; First:=0; Styled:=ProseFormatName(Node)<>''; Content:=Node;
    if (Node.Kind=mkGroup) and (Node.Prefix='{') then begin
      { Declarations remain real editable children. Treat their leading run
        as formatting when splitting a visual text selection. }
      if (Node.Children.Count=1) and (TMathNode(Node.Children[0]).Kind=mkRow) then Content:=TMathNode(Node.Children[0]);
      for I:=0 to Content.Children.Count-1 do begin
        Child:=TMathNode(Content.Children[I]);
        if (Child.Kind=mkProse) and (Trim(Child.Text)='') then begin
          Prefix:=Prefix+Child.TeX; First:=I+1; Continue;
        end;
        if not (Child.Kind in [mkUnknownCommand,mkTextCommand]) then Break;
        P:=1; Command:=ReadTeXCommand(Child.TeX,P); if not IsTextStyleSwitch(Command) then Break;
        Styled:=True; Prefix:=Prefix+Child.TeX; First:=I+1;
      end;
    end;
    if Styled then begin
      Body:='';
      for I:=First to Content.Children.Count-1 do Body:=Body+Slice(TMathNode(Content.Children[I]));
      if Body='' then Exit;
      Prefix:=StripTextStylePrefix(Prefix,StripCommand);
      if Prefix='' then Exit(Body);
      Exit(Prefix+Body+Node.Suffix);
    end;
    C:=L+Length(Node.Prefix); D:=R-Length(Node.Suffix);
    Result:=Part(L,Length(Node.Prefix));
    if Node.Kind in MathTextKinds then
      Result:=Result+Part(C,Length(Node.Text));
    for I:=0 to Node.Children.Count-1 do Result:=Result+Slice(TMathNode(Node.Children[I]));
    Result:=Result+Part(D,Length(Node.Suffix));
  end;
begin
  Index:=TMathSourceIndex.ForRead(Root);
  try Result:=Slice(Root); finally Index.Free; end;
end;

function BodyClipboardFragment(Root:TMathNode; const Source:string; A,B:Integer;
  MathMode:Boolean):string;
var Position:Integer; Index:TMathSourceIndex;
  function MathFragment(Node:TMathNode; First,Last:Integer):string;
  var TextNode:TMathNode; Start,Finish:Integer;
    procedure FindText(N:TMathNode);
    var I,L,R:Integer;
    begin
      L:=N.SourceStart; R:=L+MathSourceLength(N);
      if (First<L) or (Last>R) then Exit;
      if (N.Kind=mkCommand) and (N.Text='\text') and (N.Children.Count>0) then TextNode:=TMathNode(N.Children[0]);
      for I:=0 to N.Children.Count-1 do FindText(TMathNode(N.Children[I]));
    end;
  begin
    TextNode:=nil; FindText(Node);
    if TextNode<>nil then begin
      Start:=MathSourceOffset(TextNode); Finish:=Start+TextNode.BodyLength;
      Exit(ProseFragment(TextNode,Source,Max(First,Start),Min(Last,Finish)));
    end;
    if Node.Kind=mkFormula then begin
      Start:=Node.SourceStart; Finish:=Start+MathSourceLength(Node);
      if (First<=Start) and (Last>=Finish) and (Node.Prefix<>'') then Exit(Node.TeX);
      First:=Max(First,Start+Length(Node.Prefix)); Last:=Min(Last,Finish-Length(Node.Suffix));
    end;
    Result:=ProseFragment(Node,Source,First,Last);
    if Result<>'' then Result:='$'+Result+'$';
  end;
  procedure Visit(Node:TMathNode);
  var I,L,R:Integer;
  begin
    L:=Node.SourceStart; R:=L+MathSourceLength(Node);
    if (R<=A) or (L>=B) then Exit;
    { Keep complete formulas with their surrounding text and formatting.
      Only partial or inferred formulas need their own delimiters. }
    if (A<=L) and (B>=R) and ((Node.Kind in [mkDefinition,mkUnknownCommand]) or Node.NativePackage or
       ((Node.Kind=mkFormula) and (Node.Prefix<>''))) then Exit;
    if Node.Kind=mkFormula then begin
      if Position<Max(A,L) then Result:=Result+ProseFragment(Root,Source,Position,Max(A,L));
      Result:=Result+MathFragment(Node,Max(A,L),Min(B,R)); Position:=Min(B,R); Exit;
    end;
    for I:=0 to Node.Children.Count-1 do Visit(TMathNode(Node.Children[I]));
  end;
begin
  A:=EnsureRange(A,0,Length(Source)); B:=EnsureRange(B,A,Length(Source));
  Index:=TMathSourceIndex.ForRead(Root);
  try
    if MathMode then Exit(MathFragment(Root,A,B));
    Result:=''; Position:=A; Visit(Root);
    if Position<B then Result:=Result+ProseFragment(Root,Source,Position,B);
  finally Index.Free; end;
end;

function ToggleSourceComment(const Source:string):string;
var Lines:TStringList; I,P:Integer; Uncomment,Found:Boolean; S:string;
begin
  Lines:=TStringList.Create;
  try
    Lines.Text:=Source; Uncomment:=True; Found:=False;
    for I:=0 to Lines.Count-1 do begin
      S:=Lines[I]; P:=1; while (P<=Length(S)) and (S[P] in [' ',#9]) do Inc(P);
      if P>Length(S) then Continue; Found:=True;
      if S[P]<>'%' then Uncomment:=False;
    end;
    Result:='';
    for I:=0 to Lines.Count-1 do begin
      S:=Lines[I]; P:=1; while (P<=Length(S)) and (S[P] in [' ',#9]) do Inc(P);
      if Uncomment and Found then begin
        if (P<=Length(S)) and (S[P]='%') then begin
          Delete(S,P,1); if (P<=Length(S)) and (S[P]=' ') then Delete(S,P,1);
        end;
      end else Insert('% ',S,P);
      if I>0 then Result:=Result+LineEnding; Result:=Result+S;
    end;
    if (Source<>'') and (Source[Length(Source)]=#10) then Result:=Result+LineEnding;
  finally Lines.Free; end;
end;

procedure CompactProseFormatting(var Source:string; var A,B:Integer);
type TDeletion=record Start,Count:Integer; end;
var Root:TMathNode; Deletes:array of TDeletion; I,J:Integer; D:TDeletion; Index:TMathSourceIndex;
  procedure Remove(Start,Count:Integer);
  var K:Integer;
  begin
    if Count=0 then Exit;
    K:=Length(Deletes); SetLength(Deletes,K+1); Deletes[K].Start:=Start; Deletes[K].Count:=Count;
  end;
  procedure Visit(Node:TMathNode; const InheritedPrefix:string);
  var K,Start:Integer; N,Previous:TMathNode; Prefix,Scope,Style:string;
  begin
    Prefix:=Node.Prefix; Scope:=InheritedPrefix; Style:=ProseFormatName(Node);
    if Style<>'' then begin
      Start:=MathSourceOffset(Node)-Length(Prefix);
      { Nested emphasis reverses its inherited style; nested underlining adds
        a second rule. Those wrappers are not redundant. }
      if (Prefix=InheritedPrefix) and (Style<>'\emph') and (Style<>'\underline') then begin
        Remove(Start,Length(Prefix)); Remove(Start+MathSourceLength(Node)-Length(Node.Suffix),Length(Node.Suffix));
      end else Scope:=Prefix;
    end;
    Previous:=nil;
    for K:=0 to Node.Children.Count-1 do begin
      N:=TMathNode(Node.Children[K]); Visit(N,Scope);
      if MathSourceLength(N)=0 then Continue;
      if (Previous<>nil) and (ProseFormatName(Previous)<>'') and
         (Previous.Prefix=N.Prefix) and (Previous.Suffix=N.Suffix) and
         (N.Prefix<>Scope) then begin
        Start:=N.SourceStart;
        Remove(Start-Length(Previous.Suffix),Length(Previous.Suffix)+Length(N.Prefix));
      end;
      Previous:=N;
    end;
  end;
  procedure MapOffset(var Offset:Integer; Start,Count:Integer);
  begin
    if Offset>=Start+Count then Dec(Offset,Count)
    else if Offset>Start then Offset:=Start;
  end;
begin
  Root:=ParseParagraph(Source,nil);
  try
    if not Root.MatchesSource(Source) then Exit;
    Index:=TMathSourceIndex.Create(Root);
    try Visit(Root,''); finally Index.Free; end;
  finally Root.Free; end;
  { Apply right to left so the original offsets remain valid. }
  for I:=1 to High(Deletes) do begin
    D:=Deletes[I]; J:=I-1;
    while (J>=0) and (Deletes[J].Start<D.Start) do begin Deletes[J+1]:=Deletes[J]; Dec(J); end;
    Deletes[J+1]:=D;
  end;
  for I:=0 to High(Deletes) do begin
    D:=Deletes[I]; Delete(Source,D.Start+1,D.Count);
    MapOffset(A,D.Start,D.Count); MapOffset(B,D.Start,D.Count);
  end;
end;

function ReplaceProseRange(Root:TMathNode; const Source:string; A,B:Integer;
  const Value:string; out Caret:Integer; CompactStyles:Boolean):string;
var Repair:Boolean; Other:Integer; Index:TMathSourceIndex;
  procedure Check(Node:TMathNode);
  var L,R,I:Integer;
  begin
    L:=MathSourceOffset(Node); R:=L+Node.BodyLength;
    if (A>=R+Length(Node.Suffix)) or (B<=L-Length(Node.Prefix)) or Repair then Exit;
    if (ProseFormatName(Node)<>'') and (((A>=L) and (A<R+Length(Node.Suffix)) and (B>R)) or
       ((A<L) and (B>=L) and (B<R+Length(Node.Suffix)))) then Repair:=True;
    for I:=0 to Node.Children.Count-1 do Check(TMathNode(Node.Children[I]));
  end;
begin
  Index:=TMathSourceIndex.ForRead(Root);
  try
    Repair:=False; Check(Root);
    if not Repair then begin
      Result:=ReplaceSourceRange(Source,A,B,Value); Caret:=A+Length(Value); Exit;
    end;
    Result:=ProseFragment(Root,Source,0,A)+Value; Caret:=Length(Result);
    Result:=Result+ProseFragment(Root,Source,B,Length(Source)); Other:=Caret;
  finally Index.Free; end;
  if CompactStyles then CompactProseFormatting(Result,Caret,Other);
end;
end.
