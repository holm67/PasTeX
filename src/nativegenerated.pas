unit NativeGenerated;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses TeXContext, TeXStyles;
type
  TGeneratedRow=record
    Text,LabelText,Page:string;
    Indent:Double;
    Offset:Integer;
    Bold,Title,Leaders:Boolean;
  end;
  TGeneratedRows=array of TGeneratedRow;
function NativeGeneratedRows(const Command,Source:string; Context:TTeXContext; Styles:TTeXStyles=nil):TGeneratedRows;
implementation
uses Classes, SysUtils, Math, TeXMacros, TeXSectioning, TeXDocument, BibliographyData, TeXBibliography;
function NativeGeneratedRows(const Command,Source:string; Context:TTeXContext; Styles:TTeXStyles):TGeneratedRows;
var P,Q,A,Depth,TocDepth,Level,Count:Integer; Active,Cmd,Name,ShortTitle,Title,Text,Options,Wanted,Extension:string;
    Starred,Chapters,NoHeading,HasShortTitle:Boolean; Mark:TContextMark; Item:TBibliographyItem;
    List:TBibDirective; Entries:TBibliographyItems;
  procedure Add(const Text,LabelText,Page:string; Offset:Integer; Indent:Double; Bold,Title,Leaders:Boolean);
  var I:Integer;
  begin
    I:=Count; Inc(Count); if I=Length(Result) then SetLength(Result,2*I+16);
    Result[I].Text:=Text; Result[I].LabelText:=LabelText;
    Result[I].Page:=Page; Result[I].Offset:=Offset; Result[I].Indent:=Indent;
    Result[I].Bold:=Bold; Result[I].Title:=Title; Result[I].Leaders:=Leaders;
  end;
begin
  Result:=nil; if Context=nil then Exit;
  Active:=Context.ActiveSource; Count:=0;
  if Styles=nil then Styles:=Context.Styles;
  Chapters:=Styles.HasChapters;
  if Chapters then Name:='chapter' else Name:='section';
  if IsContentsTeXCommand(Command) then begin
    TocDepth:=3-Ord(Chapters);
    case Command of
      'tableofcontents':begin
        Wanted:=''; Extension:='toc'; Title:=Styles.Name('contentsname','Contents');
        TocDepth:=TeXCounterSetting(Active,'tocdepth',TocDepth);
      end;
      'listoffigures':begin Wanted:='figure'; Extension:='lof'; Title:=Styles.Name('listfigurename','List of Figures'); end;
      else begin Wanted:='table'; Extension:='lot'; Title:=Styles.Name('listtablename','List of Tables'); end;
    end;
    Add('\'+Name+'*{'+Title+'}','','',-1,0,False,True,False);
    P:=Length(Context.StylePreamble)+1;
    while NextTeXCommand(Active,P,Cmd,@A) do begin
      Dec(A);
      if Cmd='addcontentsline' then begin
        Text:=ReadTeXGroup(Active,P,'{','}'); Name:=ReadTeXGroup(Active,P,'{','}'); Title:=ReadTeXGroup(Active,P,'{','}');
        if Text<>Extension then Continue;
        if Wanted='' then Depth:=Max(0,SectionIndex(Name)-2+Ord(Chapters)) else Depth:=1;
        Add(ReferenceTitle(Title),'',Context.NativePageNumber(A),A,Depth*1.5,False,False,True);
        Continue;
      end;
      if Wanted='' then begin
        Level:=SectionIndex(Cmd); if Level<0 then Continue;
      end else if Cmd<>'caption' then Continue;
      Starred:=Copy(Active,P,1)='*'; if Starred then Inc(P);
      SkipTeXSpace(Active,P); HasShortTitle:=Copy(Active,P,1)='[';
      if HasShortTitle then ShortTitle:=ReadTeXGroup(Active,P,'[',']');
      Title:=ReadTeXGroup(Active,P,'{','}'); if HasShortTitle then Title:=ShortTitle;
      if Starred then Continue;
      Mark:=Context.Mark(A);
      if Wanted<>'' then begin
        if (Mark<>nil) and (Mark.Counter=Wanted) then
          Add(ReferenceTitle(Title),Mark.Number,Context.NativePageNumber(A),A,1.5,False,False,True);
      end else if Level-1<=TocDepth then begin
        Text:=''; if Mark<>nil then Text:=Mark.Number;
        Depth:=Max(0,Level-2+Ord(Chapters));
        case Depth of 0:Q:=0; 1:Q:=15; 2:Q:=38; 3:Q:=70; else Q:=100; end;
        Add(ReferenceTitle(Title),Text,Context.NativePageNumber(A),A,Q/10,Depth=0,False,Depth>0);
      end;
    end;
  end else begin
    P:=1;
    while NextBibDirective(Source,P,List) do begin
      if (List.Name='bibliographystyle') or (Copy(List.Name,1,3)='add') then Continue;
      Title:=''; NoHeading:=False; Options:='';
      if List.Name<>'bibliography' then Options:=List.Value;
      Q:=1;
      while Q<=Length(Options) do if SplitTeXOption(NextTeXListItem(Options,Q),Cmd,Text) then
        case Cmd of
          'title':Title:=Text;
          'heading':NoHeading:=Text='none';
        end;
      Entries:=Context.Bibliography.FormattedItems(Options);
      if (Length(Entries)=0) and (List.Name<>'bibliography') then Continue;
      if Title='' then begin
        if Chapters then Title:=Styles.Name('bibname','Bibliography') else Title:=Styles.Name('refname','References');
      end;
      if not NoHeading then Add('\'+Name+'*{'+Title+'}','','',-1,0,False,True,False);
      for Item in Entries do
        Add(Item.Text,Item.LabelText,'',Context.Bibliography.CitationOffset(Item.Key),0,False,False,False);
    end;
  end;
  SetLength(Result,Count);
end;
end.
